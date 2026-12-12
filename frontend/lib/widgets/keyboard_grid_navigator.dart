import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shared 2D arrow-key navigator for multi-column desktop/PC grids.
///
/// Tracks per-item [FocusNode]s by grid index, scrolls lazy off-screen rows
/// into view before focusing, handles Enter/Space activation, and preserves
/// text editing when focus is inside an [EditableText].
class GridKeyboardController {
  final Map<int, FocusNode> _nodes = {};
  int _activeIndex = 0;

  int itemCount = 0;
  int crossAxisCount = 4;
  double? itemExtent;
  double mainAxisSpacing = 12;
  double topPadding = 12;
  ScrollController? scrollController;

  int get activeIndex => _activeIndex;

  void updateMetrics({
    required int itemCount,
    required int crossAxisCount,
    ScrollController? scrollController,
    double? itemExtent,
    double mainAxisSpacing = 12,
    double topPadding = 12,
  }) {
    this.itemCount = itemCount;
    this.crossAxisCount = crossAxisCount;
    if (scrollController != null) this.scrollController = scrollController;
    this.itemExtent = itemExtent;
    this.mainAxisSpacing = mainAxisSpacing;
    this.topPadding = topPadding;
  }

  /// Returns a lazily created [FocusNode] bound to grid slot [index].
  FocusNode focusNodeFor(int index) {
    return _nodes.putIfAbsent(index, () {
      final node = FocusNode(debugLabel: 'grid_item_$index');
      node.addListener(() {
        if (node.hasFocus) _activeIndex = index;
      });
      return node;
    });
  }

  /// Moves focus to grid item [index], scrolling [scrollController] if needed.
  void focusIndex(
    int index, {
    int? itemCount,
    int? crossAxisCount,
    ScrollController? scrollController,
    double? itemExtent,
    double? mainAxisSpacing,
    double? topPadding,
    bool disableAnimations = false,
  }) {
    final effectiveCount = itemCount ?? this.itemCount;
    final effectiveCols = crossAxisCount ?? this.crossAxisCount;
    final effectiveScroll = scrollController ?? this.scrollController;
    final effectiveExtent = itemExtent ?? this.itemExtent;
    final effectiveSpacing = mainAxisSpacing ?? this.mainAxisSpacing;
    final effectivePadding = topPadding ?? this.topPadding;

    if (effectiveCount <= 0) return;
    final clamped = index.clamp(0, effectiveCount - 1);
    _activeIndex = clamped;

    if (effectiveScroll != null && effectiveScroll.hasClients) {
      final pos = effectiveScroll.position;
      final vpTop = effectiveScroll.offset;
      final vpBottom = vpTop + pos.viewportDimension;
      double? targetOffset;

      if (effectiveExtent != null && effectiveCols > 0) {
        final row = clamped ~/ effectiveCols;
        final itemTop =
            effectivePadding + row * (effectiveExtent + effectiveSpacing);
        final itemBottom = itemTop + effectiveExtent;

        if (itemTop < vpTop) {
          targetOffset = (itemTop - 8).clamp(0.0, pos.maxScrollExtent);
        } else if (itemBottom > vpBottom) {
          targetOffset = (itemBottom - pos.viewportDimension + 16)
              .clamp(0.0, pos.maxScrollExtent);
        }
      } else if (clamped == 0 && vpTop > 1.0) {
        targetOffset = 0.0;
      } else if (clamped == effectiveCount - 1 &&
          (pos.maxScrollExtent - vpTop).abs() > 1.0) {
        targetOffset = pos.maxScrollExtent;
      }

      Future<void>? scrollFuture;
      if (targetOffset != null && (targetOffset - vpTop).abs() > 1.0) {
        if (disableAnimations) {
          effectiveScroll.jumpTo(targetOffset);
        } else {
          scrollFuture = effectiveScroll.animateTo(
            targetOffset,
            duration: const Duration(milliseconds: 140),
            curve: Curves.easeOutCubic,
          );
        }
      }

      final node = focusNodeFor(clamped);
      final ctx = node.context;
      if (ctx != null && ctx.mounted) {
        node.requestFocus();
        Scrollable.ensureVisible(
          ctx,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
          duration: disableAnimations
              ? Duration.zero
              : const Duration(milliseconds: 140),
        );
        return;
      }

      void requestDeferred() {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final deferred = _nodes[clamped];
          if (deferred != null && deferred.canRequestFocus) {
            deferred.requestFocus();
          }
        });
      }

      if (scrollFuture != null) {
        scrollFuture.then((_) => requestDeferred());
      } else {
        requestDeferred();
      }
      return;
    }

    final node = focusNodeFor(clamped);
    final ctx = node.context;
    if (ctx != null && ctx.mounted) {
      node.requestFocus();
      Scrollable.ensureVisible(
        ctx,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 140),
      );
      return;
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final deferred = _nodes[clamped];
      if (deferred != null && deferred.canRequestFocus) {
        deferred.requestFocus();
      }
    });
  }

  int? _focusedIndex(int itemCount) {
    for (final entry in _nodes.entries) {
      if (entry.key < itemCount && entry.value.hasFocus) {
        return entry.key;
      }
    }
    return null;
  }

  /// Handles Arrow, Home/End, and Enter/Space key events for the grid.
  ///
  /// Returns [KeyEventResult.ignored] when [EditableText] owns focus or when
  /// pressing past a grid boundary without a handler so native scroll works.
  KeyEventResult handleKeyEvent(
    KeyEvent event, {
    int? itemCount,
    int? crossAxisCount,
    required ValueChanged<int> onActivate,
    FocusNode? exitTopFocus,
    ScrollController? scrollController,
    double? itemExtent,
    double? mainAxisSpacing,
    double? topPadding,
    bool disableAnimations = false,
    bool allowEntryFromOutside = false,
  }) {
    final effectiveCount = itemCount ?? this.itemCount;
    final effectiveCols = crossAxisCount ?? this.crossAxisCount;
    if (effectiveCount <= 0 || effectiveCols <= 0) {
      return KeyEventResult.ignored;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final kb = HardwareKeyboard.instance;
    if (kb.isControlPressed || kb.isAltPressed || kb.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final primaryCtx = FocusManager.instance.primaryFocus?.context;
    if (primaryCtx != null &&
        (primaryCtx.widget is EditableText ||
            primaryCtx.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return KeyEventResult.ignored;
    }

    final cur = _focusedIndex(effectiveCount);
    if (cur == null && !allowEntryFromOutside) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (cur != null &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space)) {
      onActivate(cur);
      return KeyEventResult.handled;
    }

    int? next;
    if (key == LogicalKeyboardKey.arrowRight) {
      if (cur == null) {
        next = _activeIndex.clamp(0, effectiveCount - 1);
      } else if (cur + 1 < effectiveCount) {
        next = cur + 1;
      } else {
        return KeyEventResult.ignored;
      }
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      if (cur == null) {
        next = _activeIndex.clamp(0, effectiveCount - 1);
      } else if (cur - 1 >= 0) {
        next = cur - 1;
      } else {
        return KeyEventResult.ignored;
      }
    } else if (key == LogicalKeyboardKey.arrowDown) {
      if (cur == null) {
        next = _activeIndex.clamp(0, effectiveCount - 1);
      } else if (cur + effectiveCols < effectiveCount) {
        next = cur + effectiveCols;
      } else if ((cur ~/ effectiveCols) <
          ((effectiveCount - 1) ~/ effectiveCols)) {
        next = effectiveCount - 1;
      } else {
        return KeyEventResult.ignored;
      }
    } else if (key == LogicalKeyboardKey.arrowUp) {
      if (cur == null) {
        next = _activeIndex.clamp(0, effectiveCount - 1);
      } else if (cur - effectiveCols >= 0) {
        next = cur - effectiveCols;
      } else if (exitTopFocus != null && exitTopFocus.canRequestFocus) {
        exitTopFocus.requestFocus();
        return KeyEventResult.handled;
      } else {
        return KeyEventResult.ignored;
      }
    } else if (key == LogicalKeyboardKey.home) {
      next = 0;
    } else if (key == LogicalKeyboardKey.end) {
      next = effectiveCount - 1;
    } else {
      return KeyEventResult.ignored;
    }

    focusIndex(
      next,
      itemCount: effectiveCount,
      crossAxisCount: effectiveCols,
      scrollController: scrollController,
      itemExtent: itemExtent,
      mainAxisSpacing: mainAxisSpacing,
      topPadding: topPadding,
      disableAnimations: disableAnimations,
    );
    return KeyEventResult.handled;
  }

  /// Moves focus from a search field down into the first grid card on `↓`.
  KeyEventResult handleSearchKeyEvent(
    KeyEvent event, {
    int? itemCount,
    int? crossAxisCount,
    ScrollController? scrollController,
    double? itemExtent,
    double? mainAxisSpacing,
    double? topPadding,
    bool disableAnimations = false,
  }) {
    final effectiveCount = itemCount ?? this.itemCount;
    if (effectiveCount <= 0) return KeyEventResult.ignored;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.arrowDown) {
      focusIndex(
        0,
        itemCount: effectiveCount,
        crossAxisCount: crossAxisCount,
        scrollController: scrollController,
        itemExtent: itemExtent,
        mainAxisSpacing: mainAxisSpacing,
        topPadding: topPadding,
        disableAnimations: disableAnimations,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void dispose() {
    for (final node in _nodes.values) {
      node.dispose();
    }
    _nodes.clear();
  }
}
