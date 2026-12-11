// lib/utils/category_navigation_helper.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../screens/ad/ad_hub_screen.dart';
import '../screens/form_i_v_selection_screen.dart';
import '../screens/form_vi_selection_screen.dart';
import '../screens/history_sheeter/history_sheeter_hub_screen.dart';
import '../screens/module_hub_screen.dart';
import '../screens/mpda/mpda_hub_screen.dart';
import '../screens/nc/nc_hub_screen.dart';
import '../screens/no_form_configured_screen.dart';
import '../screens/rti/rti_hub_screen.dart';
import '../services/ad_service.dart';
import '../screens/juvenile_hub_screen.dart';
import '../screens/victim_hub_screen.dart';
import '../screens/itsso_hub_screen.dart';
import '../screens/dar_hub_screen.dart';
import '../screens/irad_hub_screen.dart';
import '../modules/passport/screens/passport_hub_screen.dart';
import '../modules/licence/screens/licence_hub_screen.dart';
import '../services/case_service.dart';
import '../services/history_sheeter_service.dart';
import '../services/mpda_service.dart';
import '../services/nc_service.dart';
import '../services/rti_service.dart';
import '../modules/muddemal/screens/muddemal_main_screen.dart';
import '../theme/app_theme.dart';
import 'common_form_module.dart';

/// Centralized category navigation helper to handle drill-down hierarchies.
///
/// Ensures both Group page and Standalone Dashboard navigation paths use
/// the exact same children-check logic:
/// 1. Call GET /api/categories/{id}/children/
/// 2. If categoryCode matches target_category_code from /api/rti/config/ -> navigate to [RTIHubScreen]
/// 3. If category has no DB row or form bundle -> navigate to [NoFormConfiguredScreen]
/// 4. If children exist -> navigate to/render sub-tiles ([FormIVSelectionScreen] with [initialCategory])
/// 5. If legitimate case tab -> navigate to [ModuleHubScreen]
class CategoryNavigationHelper {
  static final Map<String, List<Map<String, dynamic>>> _childrenCache = {};
  static DateTime? _lastNavAt;
  static String? _lastNavKey;
  static Future<void>? _warmUpFuture;

  /// True for a brief window after a route push to prevent duplicate-tap stacks.
  static bool get isNavigationLocked {
    final last = _lastNavAt;
    if (last == null) return false;
    return DateTime.now().difference(last).inMilliseconds < 400;
  }

  static bool _isLockedFor(String key) {
    if (_lastNavKey != key) return false;
    return isNavigationLocked;
  }

  /// Marks the start of a route push so rapid repeated taps are ignored.
  static void markNavigated([String? key]) {
    _lastNavAt = DateTime.now();
    _lastNavKey = key;
  }

  /// Pre-warms category and hub config caches in parallel so taps open fast.
  static Future<void> warmUp() {
    return _warmUpFuture ??= Future.wait<dynamic>([
      CaseService().fetchAllCategories(),
      RtiService().fetchConfig(),
      HistorySheeterService().fetchConfig(),
      MpdaService().fetchConfig(),
      NcService().fetchConfig(),
      AdService().fetchConfig(),
    ]).catchError((_) => <dynamic>[]).whenComplete(() => _warmUpFuture = null);
  }

  /// Fetch and cache child categories for a category name or ID.
  static Future<List<Map<String, dynamic>>> getChildren(
    dynamic category, {
    dynamic categoryId,
    bool forceRefresh = false,
  }) async {
    final target = categoryId ?? category;
    final key = target.toString().trim().toLowerCase();
    if (!forceRefresh && _childrenCache.containsKey(key)) {
      if (_staleKeys.remove(key)) {
        // Shown at once; the fresh list replaces it for the next tap.
        unawaited(_load(category, target, key, forceRefresh: true)
            .catchError((_) => <Map<String, dynamic>>[]));
      }
      return _childrenCache[key]!;
    }
    return _load(category, target, key, forceRefresh: forceRefresh);
  }

  static Future<List<Map<String, dynamic>>> _load(
    dynamic category,
    dynamic target,
    String key, {
    required bool forceRefresh,
  }) async {
    final children = await CaseService().fetchCategoryChildren(
      target,
      forceRefresh: forceRefresh,
    );
    _childrenCache[key] = children;
    _staleKeys.remove(key);
    if (category != null) {
      final nameKey = category.toString().trim().toLowerCase();
      _childrenCache[nameKey] = children;
      _staleKeys.remove(nameKey);
    }
    return children;
  }

  /// Children lists kept from before; refreshed in the background on use.
  static final Set<String> _staleKeys = {};

  /// Same user, lists getting old: keep them, refresh each one when used.
  static void markAllStale() {
    _staleKeys
      ..clear()
      ..addAll(_childrenCache.keys);
  }

  /// Synchronously get cached children if available.
  static List<Map<String, dynamic>>? getCachedChildren(dynamic category) {
    return _childrenCache[category.toString().trim().toLowerCase()];
  }

  /// Prime the cache manually if children are already known.
  static void primeCache(
      dynamic category, List<Map<String, dynamic>> children) {
    _childrenCache[category.toString().trim().toLowerCase()] = children;
  }

  /// Clear in-memory children cache.
  static void clearCache() {
    _childrenCache.clear();
    _staleKeys.clear();
  }

  static int? _groupIdOf(Map<String, dynamic> cat) {
    final g = cat['group'] ?? cat['group_id'];
    if (g is Map) return int.tryParse('${g['group_id'] ?? g['id']}');
    return g == null ? null : int.tryParse(g.toString());
  }

  /// The top-level "1 to 5" (group 1) or "Part 6" (group 2) category that a
  /// dashboard tile label refers to, if any. Names are compared ignoring case,
  /// spaces and punctuation ("COIN" = "Coin", "Crime against\nWomen" =
  /// "Crime Against Women"); labels written differently but with the same
  /// section numbers ("CRPC 156(3) / BNSS 175(3)" = "Sec 156(3)/175(3)(BNSS)")
  /// also match.
  static Map<String, dynamic>? findGroupTwin(
    List<Map<String, dynamic>> allCats,
    String label,
  ) {
    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    String digits(String s) => s.replaceAll(RegExp(r'[^0-9]'), '');
    final n = norm(label);
    final d = digits(label);
    if (n.isEmpty) return null;

    final groupRows = allCats.where((c) {
      final gid = _groupIdOf(c);
      return (gid == 1 || gid == 2) &&
          c['parent_category'] == null &&
          c['is_active'] != false &&
          (c['category_name']?.toString().trim().isNotEmpty ?? false);
    }).toList();

    for (final c in groupRows) {
      if (norm(c['category_name'].toString()) == n) return c;
    }
    if (d.length >= 4) {
      for (final c in groupRows) {
        if (digits(c['category_name'].toString()) == d) return c;
      }
    }
    return null;
  }

  /// Shared navigation handler for standalone dashboard tiles and global search tiles.
  static Future<void> handleDashboardCategoryTap({
    required BuildContext context,
    required String categoryName,
    required String moduleKey,
    dynamic categoryId,
    String? categoryCode,
    bool readOnly = false,
  }) async {
    final cleanName = categoryName.replaceAll('\n', ' ').trim();
    final navKey = '$cleanName|${moduleKey.trim()}|$categoryId|$categoryCode';
    if (_isLockedFor(navKey)) return;
    markNavigated(navKey);
    final keyLower = moduleKey.toLowerCase();
    final nameLower = cleanName.toLowerCase();
    final nameUpper = cleanName.toUpperCase();

    Widget? syncPage;
    if (nameLower.contains('passport') || keyLower == 'passport') {
      syncPage = const PassportHubScreen(stationName: '');
    } else if (nameLower == 'licence' ||
        nameLower == 'license' ||
        keyLower == 'licence') {
      syncPage = const LicenceHubScreen(stationName: '');
    } else if (nameLower == 'sam/warrant' ||
        nameLower == 'sam warrant' ||
        nameLower == 'summons/warrant' ||
        nameLower == 'summons & warrant' ||
        keyLower == 'sam_warrant' ||
        keyLower == 'samwarrant') {
      syncPage = ModuleHubScreen(
        moduleLabel: cleanName,
        moduleKey: 'sam_warrant',
        readOnly: readOnly,
      );
    } else if (nameLower == 'victim' || keyLower == 'victim') {
      syncPage = const VictimHubScreen(stationName: 'Current Station');
    } else if (nameUpper == 'ITSSO' || keyLower == 'itsso') {
      syncPage = const ItssoHubScreen(stationName: 'All Stations');
    } else if (nameUpper == 'DAR' || keyLower == 'dar') {
      syncPage = const DarHubScreen(stationName: 'All Stations');
    } else if (nameUpper == 'IRAD' ||
        nameUpper == 'IRDA' ||
        keyLower == 'irad' ||
        keyLower == 'irda') {
      syncPage = const IradHubScreen(stationName: 'All Stations');
    } else if (nameLower == 'muddemal' || keyLower == 'muddemal') {
      syncPage = const MuddemalMainScreen();
    } else if (keyLower == 'juvenile') {
      syncPage = const JuvenileHubScreen(stationName: 'Current Station');
    }

    if (syncPage != null) {
      Navigator.push(context, AppTheme.fadeSlideRoute(page: syncPage));
      return;
    }

    // Push immediately with a skeleton loader so the tap feels instant (0ms)
    // and cannot queue duplicate screens while configs/children resolve.
    Navigator.push(
      context,
      AppTheme.fadeSlideRoute(
        page: _CategoryRouteResolverScreen(
          cleanName: cleanName,
          moduleKey: moduleKey,
          categoryId: categoryId,
          categoryCode: categoryCode,
          readOnly: readOnly,
        ),
      ),
    );
  }

  static Future<Widget> _resolveDestinationPage({
    required String cleanName,
    required String moduleKey,
    dynamic categoryId,
    String? categoryCode,
    bool readOnly = false,
  }) async {
    // 1. Fetch categories and hub configs in parallel instead of sequentially.
    final results = await Future.wait<dynamic>([
      CaseService().fetchAllCategories(),
      RtiService().fetchConfig(),
      HistorySheeterService().fetchConfig(),
      MpdaService().fetchConfig(),
      NcService().fetchConfig(),
      AdService().fetchConfig(),
    ]);

    final allCats = results[0] as List<Map<String, dynamic>>;
    final rtiConfig = results[1] as Map<String, dynamic>;
    final hsConfig = results[2] as Map<String, dynamic>;
    final mpdaConfig = results[3] as Map<String, dynamic>;
    final ncConfig = results[4] as Map<String, dynamic>;
    final adConfig = results[5] as Map<String, dynamic>;

    String? resolvedCode = categoryCode;
    Map<String, dynamic>? matchedDbCategory;
    if (allCats.isNotEmpty) {
      final cleanKey = moduleKey.trim().toLowerCase().replaceAll('-', '_');

      matchedDbCategory = allCats.firstWhere(
        (c) {
          final cId = c['category_id']?.toString();
          final cCode = c['category_code']?.toString().trim();
          final cName = c['category_name']?.toString().trim();

          if (categoryId != null &&
              cId != null &&
              cId == categoryId.toString()) {
            return true;
          }
          if (categoryCode != null &&
              cCode != null &&
              cCode.toUpperCase() == categoryCode.toUpperCase()) {
            return true;
          }
          if (cCode != null && cCode.toLowerCase() == cleanKey) {
            return true;
          }
          if (cName != null &&
              cleanName.isNotEmpty &&
              cName.toLowerCase() == cleanName.toLowerCase()) {
            return true;
          }
          return false;
        },
        orElse: () => <String, dynamic>{},
      );

      if (matchedDbCategory.isNotEmpty &&
          matchedDbCategory['category_code'] != null) {
        resolvedCode = matchedDbCategory['category_code'].toString();
      }
    }

    final targetRtiCode = rtiConfig['target_category_code']?.toString().trim();
    final targetHsCode = hsConfig['target_category_code']?.toString().trim();
    final targetMpdaCode =
        mpdaConfig['target_category_code']?.toString().trim();
    final targetNcCode = ncConfig['target_category_code']?.toString().trim();
    final targetAdCode = adConfig['target_category_code']?.toString().trim();

    if ((matchedDbCategory == null || matchedDbCategory.isEmpty) &&
        resolvedCode == null &&
        allCats.isNotEmpty) {
      String norm(String s) =>
          s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
      final target = norm(cleanName);
      if (target.isNotEmpty) {
        final row = allCats.firstWhere(
          (c) => norm(c['category_name']?.toString() ?? '') == target,
          orElse: () => <String, dynamic>{},
        );
        if (row.isNotEmpty) {
          matchedDbCategory = row;
          final code = row['category_code']?.toString().trim();
          if (code != null && code.isNotEmpty) resolvedCode = code;
        }
      }
    }

    // 2. Dynamic hub routing by matching database category_code to target_category_code
    if (resolvedCode != null && resolvedCode.trim().isNotEmpty) {
      final codeUpper = resolvedCode.trim().toUpperCase();

      if (targetRtiCode != null &&
          targetRtiCode.isNotEmpty &&
          codeUpper == targetRtiCode.toUpperCase()) {
        return RTIHubScreen(
          categoryName: cleanName,
          categoryCode: resolvedCode,
          moduleKey: moduleKey,
        );
      }

      if (targetHsCode != null &&
          targetHsCode.isNotEmpty &&
          codeUpper == targetHsCode.toUpperCase()) {
        return HistorySheeterHubScreen(
          categoryName: cleanName,
          categoryCode: resolvedCode,
          moduleKey: moduleKey,
        );
      }

      if (targetNcCode != null &&
          targetNcCode.isNotEmpty &&
          codeUpper == targetNcCode.toUpperCase()) {
        return NcHubScreen(
          categoryName: cleanName,
          categoryCode: resolvedCode,
          moduleKey: moduleKey,
        );
      }

      if (targetAdCode != null &&
          targetAdCode.isNotEmpty &&
          codeUpper == targetAdCode.toUpperCase()) {
        return AdHubScreen(
          categoryName: cleanName,
          moduleKey: moduleKey,
        );
      }

      if (targetMpdaCode != null &&
          targetMpdaCode.isNotEmpty &&
          codeUpper == targetMpdaCode.toUpperCase()) {
        return MpdaHubScreen(
          categoryName: cleanName,
          categoryCode: resolvedCode,
          moduleKey: moduleKey,
        );
      }
    }

    // 3. Check children & form linkage
    final isLinkedToBaseline = isTabLinkedToCommonFormBaseline(
      moduleKey: moduleKey,
      categoryName: cleanName,
    );
    final isDedicated =
        isDedicatedFormTab(moduleKey) || isDedicatedFormTab(cleanName);
    final childrenOf = categoryId ??
        matchedDbCategory?['category_id'] ??
        matchedDbCategory?['id'];
    final children = await getChildren(cleanName, categoryId: childrenOf);

    if (children.isNotEmpty) {
      return FormIVSelectionScreen(
        initialCategory: cleanName,
        customTitle: cleanName,
        moduleKey: moduleKey,
        categoryId: childrenOf,
        mode: readOnly
            ? FormIVSelectionMode.readOnly
            : FormIVSelectionMode.browse,
      );
    }

    final twin = findGroupTwin(allCats, cleanName);
    if (twin != null) {
      final groupId = _groupIdOf(twin);
      final twinName = twin['category_name'].toString().trim();
      return groupId == 2
          ? FormVISelectionScreen(
              openCategory: twinName,
              mode: readOnly
                  ? FormVISelectionMode.readOnly
                  : FormVISelectionMode.browse,
            )
          : FormIVSelectionScreen(
              openCategory: twinName,
              customTitle: twinName,
              mode: readOnly
                  ? FormIVSelectionMode.readOnly
                  : FormIVSelectionMode.browse,
            );
    }

    final hasNoDbRow = matchedDbCategory == null || matchedDbCategory.isEmpty;
    if ((hasNoDbRow && resolvedCode == null) ||
        (!isLinkedToBaseline && !isDedicated)) {
      return NoFormConfiguredScreen(moduleLabel: cleanName);
    }

    return ModuleHubScreen(
      moduleLabel: cleanName,
      moduleKey: moduleKey,
      readOnly: readOnly,
    );
  }
}

class _CategoryRouteResolverScreen extends StatefulWidget {
  final String cleanName;
  final String moduleKey;
  final dynamic categoryId;
  final String? categoryCode;
  final bool readOnly;

  const _CategoryRouteResolverScreen({
    required this.cleanName,
    required this.moduleKey,
    this.categoryId,
    this.categoryCode,
    this.readOnly = false,
  });

  @override
  State<_CategoryRouteResolverScreen> createState() =>
      _CategoryRouteResolverScreenState();
}

class _CategoryRouteResolverScreenState
    extends State<_CategoryRouteResolverScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.45, end: 0.95).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
    _resolveAndReplace();
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  Future<void> _resolveAndReplace() async {
    final page = await CategoryNavigationHelper._resolveDestinationPage(
      cleanName: widget.cleanName,
      moduleKey: widget.moduleKey,
      categoryId: widget.categoryId,
      categoryCode: widget.categoryCode,
      readOnly: widget.readOnly,
    );
    if (!mounted) return;
    Navigator.pushReplacement(
      context,
      AppTheme.fadeSlideRoute(page: page),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.navyDark, size: 19),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          widget.cleanName,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: AppColors.navyDark,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: const Color(0xFFE2E8F0)),
        ),
      ),
      body: FadeTransition(
        opacity: _pulseAnim,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SkeletonBox(width: 92, height: 34, radius: 10),
                _SkeletonBox(width: 112, height: 34, radius: 10),
                _SkeletonBox(width: 84, height: 34, radius: 10),
              ],
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < 5; i++) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: const Row(
                  children: [
                    _SkeletonBox(width: 40, height: 40, radius: 10),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _SkeletonBox(width: 180, height: 14, radius: 6),
                          SizedBox(height: 8),
                          _SkeletonBox(width: 120, height: 11, radius: 6),
                        ],
                      ),
                    ),
                    SizedBox(width: 12),
                    _SkeletonBox(width: 64, height: 24, radius: 12),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SkeletonBox extends StatelessWidget {
  final double width;
  final double height;
  final double radius;

  const _SkeletonBox({
    required this.width,
    required this.height,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFFE2E8F0),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}
