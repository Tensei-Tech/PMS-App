// ignore_for_file: unused_element, unused_field, unused_local_variable, dead_code, use_build_context_synchronously
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../utils/police_rbac_helper.dart';
import '../providers/auth_provider.dart';

import '../modules/core/models/base_record.dart';
import '../modules/accident/providers/accident_provider.dart';
import '../modules/form_iv/providers/form_iv_provider.dart';
import '../services/case_service.dart';
import '../theme/app_theme.dart';
import '../utils/category_navigation_helper.dart';
import '../utils/common_form_module.dart';
import '../utils/ad_disposal_helper.dart';
import '../utils/case_report_pdf_helper.dart';
import '../utils/translation_helper.dart';
import '../widgets/form_iv_category_button.dart';
import '../widgets/keyboard_grid_navigator.dart';
import '../widgets/module_hub_screen_app_bar.dart';
import '../widgets/dynamic_form/dynamic_form_screen.dart';
import '../utils/category_icon_helper.dart';
import '../utils/dynamic_map_pdf.dart';
import '../utils/pdf_unicode_fonts.dart';
import '../widgets/modern_date_filter_calendar.dart';
import '../widgets/modern_date_sort_button.dart';
import '../widgets/custom_pdf_preview_dialog.dart';
import '../widgets/sub_tab_host.dart';

/// Controls where a Form I-V category tap navigates.
enum FormIVSelectionMode {
  /// Home grid browse — filter bar + cases list on this screen.
  browse,

  /// Drawer / FAB add-entry — same layout; New Case opens Form I-V entry.
  add,

  /// Read-only hub browse.
  readOnly,
}

/// Status filter tabs matching dashboard metrics.
enum FormIVStatusTab { total, pending, disposal }

/// Target date field for filtering and sorting cases.
enum FormIVDateField { incidentDate, createdAt }

/// Date sorting direction.
enum FormIVDateSortOrder { newestFirst, oldestFirst }

class FormIVSelectionScreen extends StatefulWidget {
  static const allFilterLabel = 'All';

  final FormIVSelectionMode mode;
  final String? initialCategory;
  final String? customTitle;
  final String? moduleKey;
  final dynamic categoryId;

  final FormIVStatusTab initialStatusTab;

  const FormIVSelectionScreen({
    super.key,
    this.mode = FormIVSelectionMode.add,
    this.initialCategory,
    this.customTitle,
    this.moduleKey,
    this.categoryId,
    this.openCategory,
    this.initialStatusTab = FormIVStatusTab.total,
  });

  /// Open directly on this category's case list (e.g. from a dashboard tile);
  /// Back then closes the screen instead of showing the 1-to-5 grid.
  final String? openCategory;

  static bool recordMatchesCategory(
    ModuleRecord r,
    String category, [
    Set<String>? descendants,
  ]) {
    if (category == FormIVSelectionScreen.allFilterLabel ||
        category.toLowerCase() == 'all') {
      return true;
    }

    final candidates = <String>{};
    if (r.subCategory != null && r.subCategory!.trim().isNotEmpty) {
      candidates.add(r.subCategory!.trim());
    }
    if (r.category.trim().isNotEmpty &&
        r.category != 'form_1_5' &&
        r.category != 'form_6' &&
        r.category.toLowerCase() != 'all') {
      candidates.add(r.category.trim());
    }
    final rawDisplayName = r.extraFields['moduleDisplayName'];
    if (rawDisplayName is String && rawDisplayName.trim().isNotEmpty) {
      candidates.add(rawDisplayName.trim());
    }
    final rawCat = r.extraFields['category'];
    if (rawCat is String && rawCat.trim().isNotEmpty) {
      candidates.add(rawCat.trim());
    }
    final rawSubCat =
        r.extraFields['subCategory'] ?? r.extraFields['sub_category'];
    if (rawSubCat is String && rawSubCat.trim().isNotEmpty) {
      candidates.add(rawSubCat.trim());
    }
    final rawCrimeCat = r.extraFields['crime_category'];
    if (rawCrimeCat is String && rawCrimeCat.trim().isNotEmpty) {
      candidates.add(rawCrimeCat.trim());
    }
    final rawCaseType = r.extraFields['case_type'] ?? r.extraFields['type'];
    if (rawCaseType is String && rawCaseType.trim().isNotEmpty) {
      candidates.add(rawCaseType.trim());
    }

    String normalize(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final targetNames = <String>{category, ...(descendants ?? {})};
    final normalizedTargets =
        targetNames.map(normalize).where((s) => s.isNotEmpty).toSet();

    for (final cand in candidates) {
      final normCand = normalize(cand);
      if (normCand.isEmpty) continue;

      for (final normTarget in normalizedTargets) {
        if (normCand == normTarget) return true;
        if (normCand == '${normTarget}s' || '${normCand}s' == normTarget) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  State<FormIVSelectionScreen> createState() => _FormIVSelectionScreenState();
}

class _FormIVSelectionScreenState extends State<FormIVSelectionScreen> {
  late FormIVStatusTab _selectedStatusTab;
  String? _selectedCategory;
  final List<String> _categoryBreadcrumb = [];
  final Map<String, List<Map<String, dynamic>>> _categoryChildrenCache = {};
  bool _isLoadingCategory = false;

  // Date filtering & sorting state
  DateTimeRange? _selectedDateRange;
  String? _datePresetLabel;
  FormIVDateField _dateField = FormIVDateField.incidentDate;
  FormIVDateSortOrder _dateSortOrder = FormIVDateSortOrder.newestFirst;

  bool get _readOnly => widget.mode == FormIVSelectionMode.readOnly;
  bool get _showNewCaseFab =>
      !_readOnly && _selectedCategory != null && _selectedCategory != 'All';

  List<String> _apiCategories = [];
  bool _isLoadingApiCategories = false;
  bool _isUsingFallbackCategories = false;

  /// True when the tabs come from the form_1_5_tabs table, which alone decides
  /// which tabs show (the built-in hidden list is then not applied).
  bool _usingTabTable = false;

  /// Tab name to show for a category, from form_1_5_tabs (a tab may be named
  /// differently from the category it lists).
  Map<String, String> _tabLabels = {};

  String _tabLabel(String category) => _tabLabels[category] ?? category;

  // Search over the case-type tiles.
  final TextEditingController _categorySearch = TextEditingController();
  final FocusNode _categorySearchFocus = FocusNode();
  final ScrollController _gridScroll = ScrollController();
  final ScrollController _listScroll = ScrollController();
  final GridKeyboardController _gridKeyboard = GridKeyboardController();
  final GridKeyboardController _listKeyboard = GridKeyboardController();
  late final PageController _statusPageController;
  String _categoryQuery = '';

  /// The tiles to show for the current search ("All" is hidden while typing).
  List<String> _searchedCategories(List<String> categories) {
    final q = _categoryQuery.trim().toLowerCase();
    if (q.isEmpty) return categories;
    return categories.where((c) {
      if (c == FormIVSelectionScreen.allFilterLabel) return false;
      final label = _tabLabel(c);
      final translated = TranslationHelper.translate(context, label);
      return c.toLowerCase().contains(q) ||
          label.toLowerCase().contains(q) ||
          translated.toLowerCase().contains(q);
    }).toList();
  }

  void _clearCategorySearch() {
    _categorySearch.clear();
    if (_categoryQuery.isNotEmpty) setState(() => _categoryQuery = '');
  }

  @override
  void dispose() {
    _categorySearch.dispose();
    _categorySearchFocus.dispose();
    _gridScroll.dispose();
    _listScroll.dispose();
    _gridKeyboard.dispose();
    _listKeyboard.dispose();
    _statusPageController.dispose();
    super.dispose();
  }

  List<String> get _filterOptions =>
      _apiCategories.isNotEmpty ? _apiCategories : kFormIVCaseCategories;

  @override
  void initState() {
    super.initState();
    _selectedStatusTab = widget.initialStatusTab;
    _statusPageController =
        PageController(initialPage: _selectedStatusTab.index);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<FormIVProvider>().ensureInitialized();
        if (widget.initialCategory?.toLowerCase() == 'accident' ||
            widget.moduleKey == 'accident') {
          context.read<AccidentProvider>().ensureInitialized();
        }
      }
    });
    if (widget.initialCategory != null) {
      final initCat = widget.initialCategory!.trim();
      _categoryBreadcrumb.add(initCat);
      final cached = CategoryNavigationHelper.getCachedChildren(initCat);
      if (cached != null && cached.isNotEmpty) {
        _categoryChildrenCache[initCat] = cached;
      } else {
        _loadCategoryChildren(initCat);
      }
    } else {
      _selectedCategory = widget.openCategory;
      _loadGroupCategories();
    }
  }

  Future<void> _loadCategoryChildren(String category) async {
    setState(() => _isLoadingCategory = true);
    try {
      final children = await CategoryNavigationHelper.getChildren(
        category,
        categoryId: widget.categoryId,
      );
      if (!mounted) return;
      setState(() {
        _categoryChildrenCache[category] = children;
        _isLoadingCategory = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingCategory = false);
    }
  }

  static bool _isExcludedFromFormIV(String name) {
    final lower = name.trim().toLowerCase();
    const excluded = {
      'st drugs',
      'st_drugs',
      'stdrugs',
      'prohibition',
      'gambling',
      'pocso',
      'ndps',
      'gowansh',
      'it act',
      'm.v act',
      'mv act',
      'uapa',
      // Have their own modules; not listed under 1 to 5.
      'kidnapping',
      'missing',
    };
    return excluded.contains(lower);
  }

  Future<void> _loadGroupCategories() async {
    setState(() => _isLoadingApiCategories = true);
    try {
      // The tabs table (form_1_5_tabs); older backends without it list the
      // group 1 categories instead.
      final tabs = await CaseService().fetchFormTabs('1_5');
      if (tabs.isNotEmpty) {
        TranslationHelper.registerRowLabels(tabs, 'tab_name');
        final categories = <String>[];
        final labels = <String, String>{};
        for (final t in tabs) {
          final category = CaseService.formTabCategory(t);
          if (categories.contains(category)) continue;
          categories.add(category);
          labels[category] = t['tab_name'].toString().trim();
        }
        if (mounted) {
          setState(() {
            _apiCategories = categories;
            _tabLabels = labels;
            _usingTabTable = true;
            _isLoadingApiCategories = false;
            _isUsingFallbackCategories = false;
          });
        }
        return;
      }
      final cats = await CaseService().fetchGroupCategories(1);
      if (mounted) {
        if (cats.isNotEmpty) {
          final topLevel =
              cats.where((c) => c['parent_category'] == null).toList();
          final targetList = topLevel.isNotEmpty ? topLevel : cats;
          final names = targetList
              .map((c) =>
                  (c['category_name'] ?? c['name'] ?? '').toString().trim())
              .where((n) => n.isNotEmpty && !_isExcludedFromFormIV(n))
              .toSet()
              .toList();
          setState(() {
            _apiCategories = names;
            _isLoadingApiCategories = false;
            _isUsingFallbackCategories = false;
          });
        } else {
          setState(() {
            _isLoadingApiCategories = false;
            _isUsingFallbackCategories = true;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingApiCategories = false;
          _isUsingFallbackCategories = true;
        });
      }
    }
  }

  List<String> get _currentDisplayCategories {
    if (_categoryBreadcrumb.isEmpty) {
      final options = List<String>.from(_filterOptions)
          .where((cat) => _usingTabTable || !_isExcludedFromFormIV(cat))
          .toList();
      // Tiles for categories only seen on saved cases are a fallback for when
      // the "1 to 5" list could not load; with the database list, a case under
      // a non 1-to-5 name (e.g. "Victim", "Repeat Offender") adds no tile.
      final provider = context.read<FormIVProvider>();
      for (final r in _isUsingFallbackCategories
          ? provider.records
          : const <ModuleRecord>[]) {
        final matchesAny = options.any(
          (opt) => FormIVSelectionScreen.recordMatchesCategory(r, opt),
        );
        if (!matchesAny) {
          final fallbackName = r.subCategory?.trim() ??
              r.extraFields['category']?.toString().trim() ??
              r.extraFields['moduleDisplayName']?.toString().trim() ??
              '';
          if (fallbackName.isNotEmpty &&
              !_isExcludedFromFormIV(fallbackName) &&
              !options
                  .any((o) => o.toLowerCase() == fallbackName.toLowerCase())) {
            options.add(fallbackName);
          }
        }
      }
      if (!options.contains(FormIVSelectionScreen.allFilterLabel)) {
        options.insert(0, FormIVSelectionScreen.allFilterLabel);
      }
      return options;
    }
    final parent = _categoryBreadcrumb.last;
    final children = _categoryChildrenCache[parent] ?? [];
    return children
        .map((c) => (c['category_name'] ?? c['name'] ?? '').toString())
        .where((n) => n.isNotEmpty && !_isExcludedFromFormIV(n))
        .toList();
  }

  Set<String> _getDescendantCategoryNames(String category) {
    final result = <String>{category};
    void collect(String cat) {
      final children = _categoryChildrenCache[cat];
      if (children != null) {
        for (final child in children) {
          final name =
              (child['category_name'] ?? child['name'] ?? '').toString();
          if (name.isNotEmpty && !result.contains(name)) {
            result.add(name);
            collect(name);
          }
        }
      }
    }

    collect(category);
    if (category.toLowerCase() == 'accident') {
      result.addAll([
        'Other Accident',
        'Normal Accident',
        'Road Accident',
        'Death Due to Rash Driving',
        'Other Road Accident'
      ]);
    } else if (category.toLowerCase() == 'road accident') {
      result.addAll(['Death Due to Rash Driving', 'Other Road Accident']);
    }
    return result;
  }

  Future<void> _handleCategoryTap(String category) async {
    if (category == FormIVSelectionScreen.allFilterLabel) {
      setState(() => _selectedCategory = category);
      return;
    }

    setState(() => _isLoadingCategory = true);
    try {
      List<Map<String, dynamic>> children;
      if (_categoryChildrenCache.containsKey(category)) {
        children = _categoryChildrenCache[category]!;
      } else {
        children = await CategoryNavigationHelper.getChildren(category);
        _categoryChildrenCache[category] = children;
      }

      if (!mounted) return;
      if (children.isNotEmpty) {
        setState(() {
          _isLoadingCategory = false;
          _categoryBreadcrumb.add(category);
          _selectedCategory = null;
        });
      } else {
        setState(() {
          _isLoadingCategory = false;
          _selectedCategory = category;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingCategory = false;
        _selectedCategory = category;
      });
    }
  }

  void _handleBackNavigation() {
    final rootDepth = widget.initialCategory != null ? 1 : 0;
    if (widget.openCategory != null &&
        _selectedCategory == widget.openCategory) {
      Navigator.pop(context);
    } else if (_selectedCategory != null) {
      setState(() => _selectedCategory = null);
    } else if (_categoryBreadcrumb.length > rootDepth) {
      setState(() => _categoryBreadcrumb.removeLast());
    } else {
      Navigator.pop(context);
    }
  }

  bool _isDisposalRecord(ModuleRecord r) {
    return isRecordDisposal(r);
  }

  bool _isPendingRecord(ModuleRecord r) {
    return !_isDisposalRecord(r);
  }

  DateTime _recordTargetDate(ModuleRecord r) {
    return _dateField == FormIVDateField.incidentDate
        ? r.incidentDate
        : r.createdAt;
  }

  bool _recordMatchesDate(ModuleRecord r) {
    if (_selectedDateRange == null) return true;
    final date = _recordTargetDate(r);
    final start = DateTime(
      _selectedDateRange!.start.year,
      _selectedDateRange!.start.month,
      _selectedDateRange!.start.day,
    );
    final end = DateTime(
      _selectedDateRange!.end.year,
      _selectedDateRange!.end.month,
      _selectedDateRange!.end.day,
      23,
      59,
      59,
      999,
    );
    return !date.isBefore(start) && !date.isAfter(end);
  }

  void _clearDateFilter() {
    setState(() {
      _selectedDateRange = null;
      _datePresetLabel = null;
    });
  }

  void _applyDatePreset(String label, DateTimeRange? range) {
    setState(() {
      _selectedDateRange = range;
      _datePresetLabel = range == null ? null : label;
    });
  }

  void _toggleSortOrder() {
    setState(() {
      _dateSortOrder = _dateSortOrder == FormIVDateSortOrder.newestFirst
          ? FormIVDateSortOrder.oldestFirst
          : FormIVDateSortOrder.newestFirst;
    });
  }

  String _formatDateRangeShort(DateTimeRange range) {
    final start = range.start;
    final end = range.end;
    final sameDay = start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;
    if (sameDay) {
      return DateFormat('dd MMM yyyy').format(start);
    }
    if (start.year == end.year) {
      return '${DateFormat('dd MMM').format(start)} – ${DateFormat('dd MMM yyyy').format(end)}';
    }
    return '${DateFormat('dd/MM/yy').format(start)} – ${DateFormat('dd/MM/yy').format(end)}';
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: _selectedDateRange,
      helpText: TranslationHelper.translate(context, 'Select Date Range'),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.navyMid,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: AppColors.navyDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDateRange = picked;
        _datePresetLabel = null;
      });
    }
  }

  Future<void> _pickSingleDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDateRange?.start ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      helpText: TranslationHelper.translate(context, 'Select Specific Date'),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.navyMid,
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: AppColors.navyDark,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedDateRange = DateTimeRange(start: picked, end: picked);
        _datePresetLabel = null;
      });
    }
  }

  void _showDateFilterDialog() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final hasFilter = _selectedDateRange != null;

            return Dialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F1FC),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.calendar_month_rounded,
                                size: 20,
                                color: Color(0xFF1976D2),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    TranslationHelper.translate(
                                      context,
                                      'Date Calendar & Sort',
                                    ),
                                    style: GoogleFonts.poppins(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.navyDark,
                                    ),
                                  ),
                                  Text(
                                    TranslationHelper.translate(
                                      context,
                                      'Filter cases by date and change sort order',
                                    ),
                                    style: GoogleFonts.poppins(
                                      fontSize: 12.0,
                                      color: AppColors.lightSubText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded, size: 20),
                              color: AppColors.lightSubText,
                              tooltip: 'Close',
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const Divider(height: 1, color: Color(0xFFE2E8F0)),
                        const SizedBox(height: 16),

                        // Section 1: Quick Presets
                        Text(
                          TranslationHelper.translate(
                            context,
                            'QUICK DATE PRESETS',
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _buildPresetChip(
                              label: 'All Dates',
                              isSelected: _selectedDateRange == null,
                              onTap: () {
                                _clearDateFilter();
                                setModalState(() {});
                              },
                            ),
                            _buildPresetChip(
                              label: 'Today',
                              isSelected: _datePresetLabel == 'Today',
                              onTap: () {
                                _applyDatePreset(
                                  'Today',
                                  DateTimeRange(start: today, end: today),
                                );
                                setModalState(() {});
                              },
                            ),
                            _buildPresetChip(
                              label: 'Yesterday',
                              isSelected: _datePresetLabel == 'Yesterday',
                              onTap: () {
                                final yest = today.subtract(
                                  const Duration(days: 1),
                                );
                                _applyDatePreset(
                                  'Yesterday',
                                  DateTimeRange(start: yest, end: yest),
                                );
                                setModalState(() {});
                              },
                            ),
                            _buildPresetChip(
                              label: 'This Week',
                              isSelected: _datePresetLabel == 'This Week',
                              onTap: () {
                                final startOfWeek = today.subtract(
                                  Duration(days: today.weekday - 1),
                                );
                                _applyDatePreset(
                                  'This Week',
                                  DateTimeRange(start: startOfWeek, end: today),
                                );
                                setModalState(() {});
                              },
                            ),
                            _buildPresetChip(
                              label: 'This Month',
                              isSelected: _datePresetLabel == 'This Month',
                              onTap: () {
                                final startOfMonth = DateTime(
                                  now.year,
                                  now.month,
                                  1,
                                );
                                _applyDatePreset(
                                  'This Month',
                                  DateTimeRange(
                                    start: startOfMonth,
                                    end: today,
                                  ),
                                );
                                setModalState(() {});
                              },
                            ),
                            _buildPresetChip(
                              label: 'Last 30 Days',
                              isSelected: _datePresetLabel == 'Last 30 Days',
                              onTap: () {
                                final start = today.subtract(
                                  const Duration(days: 30),
                                );
                                _applyDatePreset(
                                  'Last 30 Days',
                                  DateTimeRange(start: start, end: today),
                                );
                                setModalState(() {});
                              },
                            ),
                            _buildPresetChip(
                              label: 'This Year',
                              isSelected: _datePresetLabel == 'This Year',
                              onTap: () {
                                final startOfYear = DateTime(now.year, 1, 1);
                                _applyDatePreset(
                                  'This Year',
                                  DateTimeRange(start: startOfYear, end: today),
                                );
                                setModalState(() {});
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Section 2: Custom Pickers
                        Text(
                          TranslationHelper.translate(
                            context,
                            'CUSTOM CALENDAR PICKER',
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await _pickCustomDateRange();
                                },
                                icon: const Icon(
                                  Icons.date_range_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  TranslationHelper.translate(
                                    context,
                                    'Date Range',
                                  ),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.navyMid,
                                  side: const BorderSide(
                                    color: Color(0xFFCBD5E1),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  Navigator.pop(ctx);
                                  await _pickSingleDate();
                                },
                                icon: const Icon(
                                  Icons.calendar_today_rounded,
                                  size: 16,
                                ),
                                label: Text(
                                  TranslationHelper.translate(
                                    context,
                                    'Single Date',
                                  ),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.navyMid,
                                  side: const BorderSide(
                                    color: Color(0xFFCBD5E1),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                    horizontal: 10,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Section 3: Target Date Field
                        Text(
                          TranslationHelper.translate(
                            context,
                            'FILTER & SORT BY',
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _buildChoiceTile(
                                title: 'Incident Date',
                                subtitle: 'Crime date',
                                isSelected:
                                    _dateField == FormIVDateField.incidentDate,
                                onTap: () {
                                  setState(() {
                                    _dateField = FormIVDateField.incidentDate;
                                  });
                                  setModalState(() {});
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildChoiceTile(
                                title: 'Registration Date',
                                subtitle: 'Filing date',
                                isSelected:
                                    _dateField == FormIVDateField.createdAt,
                                onTap: () {
                                  setState(() {
                                    _dateField = FormIVDateField.createdAt;
                                  });
                                  setModalState(() {});
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Section 4: Sort Order
                        Text(
                          TranslationHelper.translate(context, 'SORT ORDER'),
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.navyDark,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _buildChoiceTile(
                                title: 'Newest First',
                                subtitle: 'Descending (↓)',
                                isSelected: _dateSortOrder ==
                                    FormIVDateSortOrder.newestFirst,
                                onTap: () {
                                  setState(() {
                                    _dateSortOrder =
                                        FormIVDateSortOrder.newestFirst;
                                  });
                                  setModalState(() {});
                                },
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _buildChoiceTile(
                                title: 'Oldest First',
                                subtitle: 'Ascending (↑)',
                                isSelected: _dateSortOrder ==
                                    FormIVDateSortOrder.oldestFirst,
                                onTap: () {
                                  setState(() {
                                    _dateSortOrder =
                                        FormIVDateSortOrder.oldestFirst;
                                  });
                                  setModalState(() {});
                                },
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // Dialog Footer Actions
                        Row(
                          children: [
                            if (hasFilter)
                              TextButton.icon(
                                onPressed: () {
                                  _clearDateFilter();
                                  Navigator.pop(ctx);
                                },
                                icon: const Icon(Icons.clear_rounded, size: 16),
                                label: Text(
                                  TranslationHelper.translate(
                                    context,
                                    'Clear Filter',
                                  ),
                                  style: GoogleFonts.poppins(
                                    fontSize: 12.0,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.red.shade700,
                                  ),
                                ),
                              ),
                            const Spacer(),
                            ElevatedButton(
                              onPressed: () => Navigator.pop(ctx),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.navyMid,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 24,
                                  vertical: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: Text(
                                TranslationHelper.translate(context, 'Apply'),
                                style: GoogleFonts.poppins(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildCategorySearchField(BuildContext context) {
    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onKeyEvent: (_, event) => _gridKeyboard.handleSearchKeyEvent(event),
      child: SizedBox(
        height: 42,
        child: TextField(
          key: const Key('form-iv-category-search'),
          controller: _categorySearch,
          focusNode: _categorySearchFocus,
          onChanged: (v) => setState(() => _categoryQuery = v),
          textInputAction: TextInputAction.search,
          style: GoogleFonts.poppins(fontSize: 13, color: AppColors.navyDark),
          decoration: InputDecoration(
            hintText: TranslationHelper.translate(context, 'Search case type'),
            hintStyle: GoogleFonts.poppins(
              fontSize: 13,
              color: const Color(0xFF94A3B8),
            ),
            prefixIcon: const Icon(Icons.search_rounded,
                size: 20, color: AppColors.navyMid),
            suffixIcon: _categoryQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded,
                        size: 18, color: AppColors.lightSubText),
                    onPressed: _clearCategorySearch,
                  ),
            filled: true,
            fillColor: Colors.white,
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 10),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: AppColors.navyMid, width: 1.4),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNoCategoryMatch(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.navyMid.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.search_off_rounded,
                size: 28, color: AppColors.navyMid),
          ),
          const SizedBox(height: 12),
          Text(
            'No case type matches "${_categoryQuery.trim()}"',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.navyDark,
            ),
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: _clearCategorySearch,
            icon: const Icon(Icons.close_rounded, size: 16),
            label: Text('Clear search',
                style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
          ),
        ]),
      ),
    );
  }

  Widget _buildPresetChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF1976D2) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color:
                isSelected ? const Color(0xFF1976D2) : const Color(0xFFCBD5E1),
          ),
        ),
        child: Text(
          TranslationHelper.translate(context, label),
          style: GoogleFonts.poppins(
            fontSize: 12.0,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? Colors.white : AppColors.navyDark,
          ),
        ),
      ),
    );
  }

  Widget _buildChoiceTile({
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFE8F1FC) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color:
                isSelected ? const Color(0xFF1976D2) : const Color(0xFFCBD5E1),
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isSelected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 14,
                  color: isSelected
                      ? const Color(0xFF1976D2)
                      : AppColors.lightSubText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    TranslationHelper.translate(context, title),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12.0,
                      fontWeight:
                          isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? const Color(0xFF1976D2)
                          : AppColors.navyDark,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(left: 20, top: 2),
              child: Text(
                subtitle,
                style: GoogleFonts.poppins(
                  fontSize: 10,
                  color: AppColors.lightSubText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<ModuleRecord> _recordsForStatus(
    List<ModuleRecord> records,
    FormIVStatusTab tab,
  ) {
    switch (tab) {
      case FormIVStatusTab.total:
        return records;
      case FormIVStatusTab.pending:
        return records.where(_isPendingRecord).toList();
      case FormIVStatusTab.disposal:
        return records.where(_isDisposalRecord).toList();
    }
  }

  List<ModuleRecord> _filteredRecordsForCategory(
    List<ModuleRecord> records,
    String category,
  ) {
    final descendants = _getDescendantCategoryNames(category);
    final categoryRecords = category == FormIVSelectionScreen.allFilterLabel
        ? records.toList()
        : records
            .where((r) => FormIVSelectionScreen.recordMatchesCategory(
                r, category, descendants))
            .toList();

    final filtered = categoryRecords.where(_recordMatchesDate).toList();

    filtered.sort((a, b) {
      final dateA = _recordTargetDate(a);
      final dateB = _recordTargetDate(b);
      return _dateSortOrder == FormIVDateSortOrder.newestFirst
          ? dateB.compareTo(dateA)
          : dateA.compareTo(dateB);
    });
    return filtered;
  }

  void _openForm(String category,
      {ModuleRecord? existingRecord,
      dynamic categoryId,
      bool readOnly = false}) async {
    final result = await Navigator.push(
      context,
      AppTheme.fadeSlideRoute(
        page: DynamicFormScreen(
          categoryId: categoryId,
          moduleLabel: category,
          moduleKey: widget.moduleKey ?? 'form_1_5',
          subCategory: category,
          existingRecord: existingRecord,
          readOnly: readOnly || (_readOnly && existingRecord != null),
        ),
      ),
    );
    if (!mounted) return;
    await context.read<FormIVProvider>().refresh();
    if (result is ModuleRecord &&
        (result.status.toLowerCase() == 'disposal' ||
            result.status.toLowerCase() == 'disposed')) {
      setState(() {
        _selectedStatusTab = FormIVStatusTab.disposal;
      });
    }
  }

  void _onNewCase() {
    String category;
    if (_selectedCategory != null &&
        _selectedCategory != FormIVSelectionScreen.allFilterLabel) {
      category = _selectedCategory!;
    } else if (_currentDisplayCategories.isNotEmpty) {
      category = _currentDisplayCategories.first;
    } else if (_categoryBreadcrumb.isNotEmpty) {
      category = _categoryBreadcrumb.last;
    } else {
      category = _filterOptions.first;
    }
    _openForm(category);
  }

  Widget _buildCaseListSkeleton() {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1600),
        child: ListView.builder(
          padding:
              const EdgeInsets.fromLTRB(AppSpacing.lg, 5, AppSpacing.lg, 88),
          itemCount: 4,
          itemBuilder: (_, __) => Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 80,
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE2E8F0),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      width: 60,
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Container(
                  width: 220,
                  height: 14,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: 150,
                  height: 12,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _exportPdf(List<ModuleRecord> dataset) async {
    if (dataset.isEmpty) return;
    final theme = await PdfUnicodeFonts.openSansTheme();

    final catLabel = _selectedCategory != null && _selectedCategory!.isNotEmpty
        ? _selectedCategory!
        : 'Form I-V';

    final rows = dataset.asMap().entries.map((entry) {
      final i = entry.key + 1;
      final r = entry.value;
      final cr = r.caseNumber.trim().isNotEmpty ? r.caseNumber.trim() : r.title;
      final category =
          r.subCategory?.isNotEmpty == true ? r.subCategory! : catLabel;

      final doc = r.extraFields[kCommonFormExtraFieldsKey] is Map
          ? Map<String, dynamic>.from(
              r.extraFields[kCommonFormExtraFieldsKey] as Map)
          : r.extraFields;
      String sectionAct = '';
      final charges = doc['charges'] ?? r.extraFields['charges'];
      if (charges is Map && charges.isNotEmpty) {
        final parts = <String>[];
        for (final val in charges.values) {
          if (val is Map) {
            final act = val['act']?.toString().trim() ?? '';
            final sections = val['sections'];
            String secStr = '';
            if (sections is List && sections.isNotEmpty) {
              secStr = sections
                  .map((s) => s.toString().trim())
                  .where((s) => s.isNotEmpty && s != '{}' && s != '[]')
                  .join(', ');
            }
            if (secStr.isNotEmpty && act.isNotEmpty) {
              parts.add('$act $secStr');
            } else if (secStr.isNotEmpty) {
              parts.add(secStr);
            } else if (act.isNotEmpty) {
              parts.add(act);
            }
          }
        }
        sectionAct = parts.join(', ');
      }

      final accused =
          (r.accused.isNotEmpty && r.accused != '-' && r.accused != '—')
              ? r.accused
              : (doc['accused_name']?.toString() ?? '—');

      final officerLoc = [
        r.assignedOfficer.trim(),
        r.stationName.trim(),
      ].where((s) => s.isNotEmpty && s != '-' && s != '—').join(' / ');

      final crimeDate = DateFormat('dd/MM/yyyy').format(r.incidentDate);

      final status = r.status.trim().isNotEmpty ? r.status.trim() : 'Pending';

      return {
        'Sr. No.': '$i',
        'CR No.': cr.isNotEmpty ? cr : '—',
        'Category': category,
        'Section / Act': sectionAct.isNotEmpty ? sectionAct : '—',
        'Accused Name': accused.isNotEmpty ? accused : '—',
        'Officer / Location': officerLoc.isNotEmpty ? officerLoc : '—',
        'Crime Date': crimeDate,
        'Status': status,
      };
    }).toList();

    final statusTitle = _selectedStatusTab == FormIVStatusTab.total
        ? 'Total Cases'
        : _selectedStatusTab == FormIVStatusTab.pending
            ? 'Pending Cases'
            : 'Disposal Cases';

    final doc = DynamicMapPdf.buildLandscapeDataTableDocument(
      theme: theme,
      title: '$catLabel Cases Report — $statusTitle',
      rows: rows,
      prependSerial: false,
      columnOrder: const [
        'Sr. No.',
        'CR No.',
        'Category',
        'Section / Act',
        'Accused Name',
        'Officer / Location',
        'Crime Date',
        'Status',
      ],
    );

    await CustomPdfPreviewDialog.show(
      context: context,
      title: '$catLabel Cases Report',
      fileName:
          '${catLabel.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}_Cases_${DateTime.now().millisecondsSinceEpoch}.pdf',
      buildPdf: (_) async => doc.save(),
    );
  }

  Widget _buildDateAndSortControls([List<ModuleRecord>? visibleRecords]) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Modern Calendar Date Filter Popover (Today, Range, Custom)
        ModernDateFilterCalendar(
          selectedDateRange: _selectedDateRange,
          datePresetLabel: _datePresetLabel,
          activeDates: visibleRecords?.map(_recordTargetDate).toSet(),
          onDateRangeChanged: (range) {
            setState(() {
              _selectedDateRange = range;
              if (range == null) _datePresetLabel = null;
            });
          },
          onPresetLabelChanged: (preset) {
            setState(() {
              _datePresetLabel = preset;
            });
          },
          isNewestFirst: _dateSortOrder == FormIVDateSortOrder.newestFirst,
          onSortOrderChanged: (newest) {
            setState(() {
              _dateSortOrder = newest
                  ? FormIVDateSortOrder.newestFirst
                  : FormIVDateSortOrder.oldestFirst;
            });
          },
        ),
        const SizedBox(width: 8),

        // Modern Date Sort Button
        ModernDateSortButton(
          selectedKey: _dateField == FormIVDateField.createdAt
              ? 'newest_created'
              : (_dateSortOrder == FormIVDateSortOrder.newestFirst
                  ? 'newest_incident'
                  : 'oldest_incident'),
          onSelected: (val) {
            setState(() {
              switch (val) {
                case 'newest_incident':
                  _dateField = FormIVDateField.incidentDate;
                  _dateSortOrder = FormIVDateSortOrder.newestFirst;
                  break;
                case 'oldest_incident':
                  _dateField = FormIVDateField.incidentDate;
                  _dateSortOrder = FormIVDateSortOrder.oldestFirst;
                  break;
                case 'newest_created':
                  _dateField = FormIVDateField.createdAt;
                  _dateSortOrder = FormIVDateSortOrder.newestFirst;
                  break;
              }
            });
          },
        ),
        if (visibleRecords != null) ...[
          const SizedBox(width: 8),
          InkWell(
            onTap: visibleRecords.isNotEmpty
                ? () => _exportPdf(visibleRecords)
                : null,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: visibleRecords.isNotEmpty
                      ? const Color(0xFFCBD5E1)
                      : const Color(0xFFE2E8F0),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.02),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.picture_as_pdf_outlined,
                    size: 15,
                    color: visibleRecords.isNotEmpty
                        ? const Color(0xFFDC2626)
                        : Colors.grey.shade400,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    TranslationHelper.translate(context, 'PDF'),
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: visibleRecords.isNotEmpty
                          ? AppColors.navyDark
                          : Colors.grey.shade400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActiveDateFilterBanner(int count) {
    if (_selectedDateRange == null) return const SizedBox.shrink();

    final label =
        _datePresetLabel ?? _formatDateRangeShort(_selectedDateRange!);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F7FF),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFBFDBFE)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.filter_alt_rounded,
            size: 14,
            color: Color(0xFF1D4ED8),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Filtered by date: $label ($count cases found)',
              style: GoogleFonts.poppins(
                fontSize: 12.0,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF1E40AF),
              ),
            ),
          ),
          InkWell(
            onTap: _clearDateFilter,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: Colors.red.shade700,
                  ),
                  const SizedBox(width: 2),
                  Text(
                    TranslationHelper.translate(context, 'Reset'),
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Colors.red.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<ModuleRecord> _sortedRecordsForTab(
      List<ModuleRecord> baseRecords, FormIVStatusTab tab) {
    final records = _recordsForStatus(baseRecords, tab);
    records.sort((a, b) {
      final dateA = _recordTargetDate(a);
      final dateB = _recordTargetDate(b);
      return _dateSortOrder == FormIVDateSortOrder.newestFirst
          ? dateB.compareTo(dateA)
          : dateA.compareTo(dateB);
    });
    return records;
  }

  void _selectStatusTab(FormIVStatusTab tab) {
    if (_selectedStatusTab != tab) {
      setState(() => _selectedStatusTab = tab);
    }
    if (_statusPageController.hasClients) {
      final target = tab.index;
      if ((_statusPageController.page?.round() ?? target) != target) {
        _statusPageController.animateToPage(
          target,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FormIVProvider>();
    List<ModuleRecord> allRecords = provider.records;

    if (widget.initialCategory?.toLowerCase() == 'accident' ||
        widget.moduleKey == 'accident') {
      final accidentRecords = context.watch<AccidentProvider>().records;
      final set = <String>{...allRecords.map((r) => r.id)};
      final combined = [...allRecords];
      for (final r in accidentRecords) {
        if (!set.contains(r.id)) {
          combined.add(r);
          set.add(r.id);
        }
      }
      allRecords = combined;
    }

    List<ModuleRecord> baseRecords = allRecords;

    if (_selectedCategory != null &&
        _selectedCategory != FormIVSelectionScreen.allFilterLabel) {
      final descendants = _getDescendantCategoryNames(_selectedCategory!);
      baseRecords = baseRecords
          .where((r) => FormIVSelectionScreen.recordMatchesCategory(
              r, _selectedCategory!, descendants))
          .toList();
    } else if (_categoryBreadcrumb.isNotEmpty) {
      final currentCategory = _categoryBreadcrumb.last;
      final descendants = _getDescendantCategoryNames(currentCategory);
      baseRecords = baseRecords
          .where((r) => FormIVSelectionScreen.recordMatchesCategory(
              r, currentCategory, descendants))
          .toList();
    }

    baseRecords = baseRecords.where(_recordMatchesDate).toList();

    final totalCount = baseRecords.length;
    final pendingCount = baseRecords.where(_isPendingRecord).length;
    final disposalCount = baseRecords.where(_isDisposalRecord).length;

    final statusRecords = _sortedRecordsForTab(baseRecords, _selectedStatusTab);

    final visibleRecords =
        _selectedCategory != null ? statusRecords : <ModuleRecord>[];

    final dateSuffix = (_selectedCategory != null && _selectedDateRange != null)
        ? ' · ${_datePresetLabel ?? _formatDateRangeShort(_selectedDateRange!)}'
        : '';

    final String subtitle;
    if (_selectedCategory == null) {
      final transCases = TranslationHelper.translate(context, 'cases');
      final transTypes = TranslationHelper.translate(context, 'types');
      if (_categoryBreadcrumb.isEmpty) {
        subtitle =
            '${statusRecords.length} $transCases · ${_filterOptions.length} $transTypes';
      } else {
        subtitle =
            '${_categoryBreadcrumb.join(' / ')} · ${_currentDisplayCategories.length} $transTypes';
      }
    } else if (_selectedCategory == FormIVSelectionScreen.allFilterLabel) {
      final transCases = TranslationHelper.translate(context, 'cases');
      subtitle = 'All Cases · ${visibleRecords.length} $transCases$dateSuffix';
    } else {
      final transCategory = TranslationHelper.translate(
        context,
        _tabLabel(_selectedCategory!),
      );
      final transCases = TranslationHelper.translate(context, 'cases');
      final prefix = _categoryBreadcrumb.isNotEmpty
          ? '${_categoryBreadcrumb.join(' / ')} / '
          : '';
      subtitle =
          '$prefix$transCategory · ${visibleRecords.length} $transCases$dateSuffix';
    }

    final Widget? actionWidget = _showNewCaseFab
        ? ModuleHubScreenAppBar.buildAddCaseButton(
            context: context,
            onPressed: _onNewCase,
          )
        : null;

    final rootDepth = widget.initialCategory != null ? 1 : 0;

    return PopScope(
      canPop: (widget.openCategory != null &&
              _selectedCategory == widget.openCategory) ||
          (_selectedCategory == null &&
              _categoryBreadcrumb.length <= rootDepth),
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: Focus(
        skipTraversal: true,
        canRequestFocus: false,
        onKeyEvent: (_, event) {
          if (_selectedCategory != null) return KeyEventResult.ignored;
          return _gridKeyboard.handleKeyEvent(
            event,
            exitTopFocus: _categorySearchFocus,
            allowEntryFromOutside: true,
            onActivate: (i) {
              final shown = _searchedCategories(_currentDisplayCategories);
              if (i >= 0 && i < shown.length) {
                _clearCategorySearch();
                _handleCategoryTap(shown[i]);
              }
            },
          );
        },
        child: Scaffold(
          backgroundColor: AppColors.lightBg,
          appBar: ModuleHubScreenAppBar(
            title: TranslationHelper.translate(
              context,
              widget.customTitle ??
                  (widget.initialCategory != null
                      ? widget.initialCategory!
                      : 'Form I-V Cases'),
            ),
            subtitle: subtitle,
            actionWidget: actionWidget,
            onBackPressed: _handleBackNavigation,
            searchFocusNode: _categorySearchFocus,
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Tab switch when opened from a two-tab dashboard tile.
              ...SubTabHost.strip(context),
              _StatusTabBar(
                selectedTab: _selectedStatusTab,
                totalCount: totalCount,
                pendingCount: pendingCount,
                disposalCount: disposalCount,
                onTabChanged: _selectStatusTab,
                trailingWidget: null,
              ),
              if (kDebugMode && _isUsingFallbackCategories)
                Container(
                  margin:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.amber.shade100,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.amber.shade700),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 16, color: Colors.amber.shade900),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'DEBUG NOTICE: Using offline fallback category list for Group 1.',
                          style: TextStyle(
                              fontSize: 11,
                              color: Colors.amber.shade900,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_isLoadingApiCategories && _apiCategories.isEmpty)
                const LinearProgressIndicator(minHeight: 2),
              if (_selectedCategory == null) ...[
                if (_isLoadingCategory)
                  const LinearProgressIndicator(minHeight: 2),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: LayoutBuilder(builder: (context, constraints) {
                    final showTitle = widget.initialCategory == null &&
                        _categoryBreadcrumb.isEmpty;
                    final title = Row(
                      children: [
                        const Icon(
                          Icons.grid_view_rounded,
                          size: 16,
                          color: AppColors.navyMid,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          TranslationHelper.translate(
                            context,
                            'Filter by Case Type',
                          ),
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                            letterSpacing: 0.2,
                          ),
                        ),
                        if (_isLoadingCategory) ...[
                          const SizedBox(width: 12),
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Color(0xFF1976D2),
                            ),
                          ),
                        ],
                      ],
                    );
                    final search = _buildCategorySearchField(context);
                    if (constraints.maxWidth < 600) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (showTitle) ...[title, const SizedBox(height: 10)],
                          search,
                        ],
                      );
                    }
                    return Row(children: [
                      if (showTitle) Expanded(child: title) else const Spacer(),
                      const SizedBox(width: 12),
                      SizedBox(width: 320, child: search),
                    ]);
                  }),
                ),
                Expanded(
                  child: PageView.builder(
                    key: const ValueKey('form_iv_status_grid_pages'),
                    controller: _statusPageController,
                    itemCount: FormIVStatusTab.values.length,
                    onPageChanged: (i) {
                      final tab = FormIVStatusTab.values[i];
                      if (_selectedStatusTab != tab) {
                        setState(() => _selectedStatusTab = tab);
                      }
                    },
                    itemBuilder: (context, tabIdx) {
                      final tab = FormIVStatusTab.values[tabIdx];
                      final tabRecords = _sortedRecordsForTab(baseRecords, tab);
                      final isActiveTab = tab == _selectedStatusTab;
                      final shown =
                          _searchedCategories(_currentDisplayCategories);
                      if (shown.isEmpty && _categoryQuery.trim().isNotEmpty) {
                        return _buildNoCategoryMatch(context);
                      }
                      return _CategoryGridView(
                        categories: shown,
                        labels: _tabLabels,
                        records: tabRecords,
                        getDescendantNames: _getDescendantCategoryNames,
                        onCategorySelected: (c) {
                          _clearCategorySearch();
                          _handleCategoryTap(c);
                        },
                        statusTabName: tab.name,
                        scrollController: isActiveTab ? _gridScroll : null,
                        keyboardController: isActiveTab ? _gridKeyboard : null,
                      );
                    },
                  ),
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border:
                        Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                  ),
                  width: double.infinity,
                  // One line: the sub-tab's name and count, then the date filter
                  // and sort. The app bar's back arrow returns to the categories.
                  child: Align(
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1600),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final isCompact = constraints.maxWidth < 600;
                          final categoryTitle = Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  TranslationHelper.translate(
                                    context,
                                    _selectedCategory!,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.navyDark,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFE8F1FC),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.full,
                                  ),
                                ),
                                child: Text(
                                  '${visibleRecords.length}',
                                  style: GoogleFonts.poppins(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF1976D2),
                                  ),
                                ),
                              ),
                            ],
                          );

                          return Row(
                            children: [
                              ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: constraints.maxWidth * 0.42,
                                ),
                                child: categoryTitle,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: _buildDateAndSortControls(
                                        visibleRecords),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                if (_selectedDateRange != null)
                  Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1600),
                      child:
                          _buildActiveDateFilterBanner(visibleRecords.length),
                    ),
                  ),
                Expanded(
                  child: PageView.builder(
                    key: const ValueKey('form_iv_status_list_pages'),
                    controller: _statusPageController,
                    itemCount: FormIVStatusTab.values.length,
                    onPageChanged: (i) {
                      final tab = FormIVStatusTab.values[i];
                      if (_selectedStatusTab != tab) {
                        setState(() => _selectedStatusTab = tab);
                      }
                    },
                    itemBuilder: (context, tabIdx) {
                      final tab = FormIVStatusTab.values[tabIdx];
                      final tabRecords = _sortedRecordsForTab(baseRecords, tab);
                      final isActiveTab = tab == _selectedStatusTab;
                      if (tabRecords.isEmpty) {
                        return provider.isLoading
                            ? _buildCaseListSkeleton()
                            : _EmptyCasesState(
                                category: _selectedCategory!,
                                readOnly: _readOnly,
                                statusTab: tab,
                                onNewCase: _showNewCaseFab ? _onNewCase : null,
                                selectedDateRange: _selectedDateRange,
                                onClearDateFilter: _clearDateFilter,
                              );
                      }
                      return Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 1600),
                          child: Builder(builder: (context) {
                            if (isActiveTab) {
                              _listKeyboard.updateMetrics(
                                itemCount: tabRecords.length,
                                crossAxisCount: 1,
                                scrollController: _listScroll,
                              );
                            }
                            return Focus(
                              skipTraversal: true,
                              canRequestFocus: false,
                              onKeyEvent: (_, event) => isActiveTab
                                  ? _listKeyboard.handleKeyEvent(
                                      event,
                                      onActivate: (i) {
                                        if (i >= 0 && i < tabRecords.length) {
                                          final rec = tabRecords[i];
                                          final canEdit = !_readOnly &&
                                              PoliceRbacHelper.canEditRecord(
                                                rec,
                                                context.read<AuthProvider>(),
                                              );
                                          CaseReportPdfHelper.view(
                                            context,
                                            rec,
                                            readOnly: _readOnly,
                                            onEdit: canEdit
                                                ? () => _openForm(
                                                      rec.subCategory
                                                                  ?.isNotEmpty ==
                                                              true
                                                          ? rec.subCategory!
                                                          : rec.title,
                                                      existingRecord: rec,
                                                    )
                                                : null,
                                          );
                                        }
                                      },
                                    )
                                  : KeyEventResult.ignored,
                              child: ListView.builder(
                                controller: isActiveTab ? _listScroll : null,
                                key: PageStorageKey(
                                  'category_${_selectedCategory}_${tab.name}',
                                ),
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.lg,
                                  5,
                                  AppSpacing.lg,
                                  88,
                                ),
                                itemCount: tabRecords.length,
                                itemBuilder: (context, index) {
                                  final record = tabRecords[index];
                                  final card = _FormIVCaseCard(
                                    record: record,
                                    readOnly: _readOnly,
                                    selectedCategory: _selectedCategory,
                                    onChargeSheetSubmitted: () async {
                                      if (!mounted) return;
                                      await context
                                          .read<FormIVProvider>()
                                          .refresh();
                                      if (!mounted) return;
                                      _selectStatusTab(
                                          FormIVStatusTab.disposal);
                                    },
                                    onEdit: () => _openForm(
                                      record.subCategory?.isNotEmpty == true
                                          ? record.subCategory!
                                          : record.title,
                                      existingRecord: record,
                                    ),
                                    onView: () {
                                      final canEdit = !_readOnly &&
                                          PoliceRbacHelper.canEditRecord(
                                            record,
                                            context.read<AuthProvider>(),
                                          );
                                      CaseReportPdfHelper.view(
                                        context,
                                        record,
                                        readOnly: _readOnly,
                                        onEdit: canEdit
                                            ? () => _openForm(
                                                  record.subCategory
                                                              ?.isNotEmpty ==
                                                          true
                                                      ? record.subCategory!
                                                      : record.title,
                                                  existingRecord: record,
                                                )
                                            : null,
                                      );
                                    },
                                  );
                                  if (!isActiveTab) return card;
                                  final rowNode =
                                      _listKeyboard.focusNodeFor(index);
                                  return Focus(
                                    focusNode: rowNode,
                                    child: ListenableBuilder(
                                      listenable: rowNode,
                                      builder: (_, child) => Container(
                                        decoration: rowNode.hasFocus
                                            ? BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                                border: Border.all(
                                                  color: AppColors.navyMid,
                                                  width: 1.5,
                                                ),
                                              )
                                            : null,
                                        child: child,
                                      ),
                                      child: card,
                                    ),
                                  );
                                },
                              ),
                            );
                          }),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

typedef _StatusTabBar = FormIVStatusTabBar;

class FormIVStatusTabBar extends StatefulWidget {
  const FormIVStatusTabBar({
    super.key,
    required this.selectedTab,
    required this.totalCount,
    required this.pendingCount,
    required this.disposalCount,
    required this.onTabChanged,
    this.trailingWidget,
    this.totalLabel,
    this.pendingLabel,
    this.disposalLabel,
  });

  /// Tab names a module gives from its database settings.
  final String? totalLabel;
  final String? pendingLabel;
  final String? disposalLabel;
  final FormIVStatusTab selectedTab;
  final int totalCount;
  final int pendingCount;
  final int disposalCount;
  final ValueChanged<FormIVStatusTab> onTabChanged;
  final Widget? trailingWidget;

  @override
  State<FormIVStatusTabBar> createState() => _FormIVStatusTabBarState();
}

class _FormIVStatusTabBarState extends State<FormIVStatusTabBar> {
  final GridKeyboardController _tabKeyboard = GridKeyboardController();

  @override
  void dispose() {
    _tabKeyboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (
        tab: FormIVStatusTab.total,
 feature/dynamic-muddemal-tadipar-preventive
        label: totalLabel ?? 'Total Cases',
        count: totalCount,
=======
        label: 'Total Cases',
        count: widget.totalCount,
        dev
        badgeBg: const Color(0xFFE8F1FC),
        badgeFg: const Color(0xFF1976D2),
      ),
      (
        tab: FormIVStatusTab.pending,
 feature/dynamic-muddemal-tadipar-preventive
        label: pendingLabel ?? 'Pending',
        count: pendingCount,
=======
        label: 'Pending',
        count: widget.pendingCount,
 dev
        badgeBg: const Color(0xFFFFF3E0),
        badgeFg: const Color(0xFFE65100),
      ),
      (
        tab: FormIVStatusTab.disposal,
feature/dynamic-muddemal-tadipar-preventive
        label: disposalLabel ?? 'Disposal',
        count: disposalCount,
=======
        label: 'Disposal',
        count: widget.disposalCount,

        badgeBg: const Color(0xFFE8F5E9),
        badgeFg: const Color(0xFF2E7D32),
      ),
    ];
    _tabKeyboard.updateMetrics(itemCount: tabs.length, crossAxisCount: 3);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 600;

        Widget buildTabItem(
          int tabIndex,
          ({
            FormIVStatusTab tab,
            String label,
            int count,
            Color badgeBg,
            Color badgeFg,
          }) item, {
          bool expand = false,
        }) {
          final isSelected = widget.selectedTab == item.tab;
          final node = _tabKeyboard.focusNodeFor(tabIndex);
          final inkWell = ListenableBuilder(
            listenable: node,
            builder: (_, __) {
              final focused = node.hasFocus;
              final tabContent = Container(
                padding: EdgeInsets.symmetric(
                  vertical: 9,
                  horizontal: isMobile ? 4 : 12,
                ),
                decoration: BoxDecoration(
                  color: focused
                      ? AppColors.navyMid.withValues(alpha: 0.05)
                      : Colors.transparent,
                  border: Border(
                    bottom: BorderSide(
                      color: isSelected
                          ? const Color(0xFF1976D2)
                          : (focused
                              ? AppColors.navyMid.withValues(alpha: 0.45)
                              : Colors.transparent),
                      width: 2.5,
                    ),
                  ),
                ),
                alignment: Alignment.center,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        TranslationHelper.translate(context, item.label),
                        style: GoogleFonts.poppins(
                          fontSize: isMobile ? 12.5 : 13.5,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                          color: isSelected
                              ? AppColors.navyDark
                              : AppColors.lightSubText,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: item.badgeBg,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Text(
                          '${item.count}',
                          style: GoogleFonts.poppins(
                            fontSize: isMobile ? 10.5 : 11,
                            fontWeight: FontWeight.w700,
                            color: item.badgeFg,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );

              return InkWell(
                focusNode: node,
                onTap: () {
                  widget.onTabChanged(item.tab);
                },
                hoverColor: Colors.transparent,
                splashColor: AppColors.navyMid.withValues(alpha: 0.08),
                child: tabContent,
              );
            },
          );

          return expand ? Expanded(child: inkWell) : inkWell;
        }

        return Focus(
          skipTraversal: true,
          canRequestFocus: false,
          onKeyEvent: (_, event) {
            if (event.logicalKey == LogicalKeyboardKey.arrowUp ||
                event.logicalKey == LogicalKeyboardKey.arrowDown) {
              return KeyEventResult.ignored;
            }
            final res = _tabKeyboard.handleKeyEvent(
              event,
              onActivate: (i) {
                if (i >= 0 && i < tabs.length) {
                  widget.onTabChanged(tabs[i].tab);
                }
              },
            );
            if (res == KeyEventResult.handled &&
                (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
                    event.logicalKey == LogicalKeyboardKey.arrowRight ||
                    event.logicalKey == LogicalKeyboardKey.home ||
                    event.logicalKey == LogicalKeyboardKey.end)) {
              final next = _tabKeyboard.activeIndex;
              if (next >= 0 && next < tabs.length) {
                widget.onTabChanged(tabs[next].tab);
              }
            }
            return res;
          },
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: Color(0xFFE2E8F0), width: 1.0),
              ),
            ),
            child: Row(
              children: [
                if (isMobile) ...[
                  for (var i = 0; i < tabs.length; i++)
                    buildTabItem(i, tabs[i], expand: true),
                ] else ...[
                  const SizedBox(width: 16),
                  for (var i = 0; i < tabs.length; i++) ...[
                    buildTabItem(i, tabs[i], expand: false),
                    const SizedBox(width: 16),
                  ],
                  const Spacer(),
                ],
                if (widget.trailingWidget != null) ...[
                  const SizedBox(width: 8),
                  widget.trailingWidget!,
                  if (!isMobile) const SizedBox(width: 16),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CategoryGridView extends StatelessWidget {
  const _CategoryGridView({
    required this.categories,
    this.labels = const {},
    required this.records,
    required this.onCategorySelected,
    this.getDescendantNames,
    this.statusTabName = 'total',
    this.scrollController,
    this.keyboardController,
  });

  final List<String> categories;

  /// Tab name shown for a category (from form_1_5_tabs), if it differs
  final Map<String, String> labels;
  final List<ModuleRecord> records;
  final ValueChanged<String> onCategorySelected;
  final Set<String> Function(String category)? getDescendantNames;
  final String statusTabName;
  final ScrollController? scrollController;
  final GridKeyboardController? keyboardController;

  int _countFor(String category) {
    if (category == FormIVSelectionScreen.allFilterLabel) {
      return records.length;
    }
    final descendants =
        getDescendantNames != null ? getDescendantNames!(category) : {category};
    return records
        .where((r) => FormIVSelectionScreen.recordMatchesCategory(
            r, category, descendants))
        .length;
  }

  IconData _iconForCategory(String category) {
    switch (category.toLowerCase()) {
      case 'murder':
      case 'attempt to murder':
        return Icons.warning_amber_rounded;
      case 'cheating':
      case 'cbt':
      case 'extortion':
        return Icons.receipt_long_outlined;
      case 'riot':
      case 'unlawful assembly':
        return Icons.groups_rounded;
      case 'rape':
      case 'molestation':
        return Icons.shield_outlined;
      case 'assault on public servant':
        return Icons.healing_outlined;
      default:
        // Shared icons for every other category
        return CategoryIconHelper.getIcon(category);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.maxWidth;
        final int cols;
        if (availableWidth >= 900) {
          cols = 4;
        } else if (availableWidth >= 650) {
          cols = 3;
        } else if (availableWidth >= 420) {
          cols = 2;
        } else {
          cols = 1;
        }

        final itemExtent = availableWidth < 600 ? 88.0 : 82.0;
        keyboardController?.updateMetrics(
          itemCount: categories.length,
          crossAxisCount: cols,
          scrollController: scrollController,
          itemExtent: itemExtent,
          mainAxisSpacing: 12,
          topPadding: 12,
        );

        return GridView.builder(
          key: PageStorageKey<String>('form_iv_category_grid_$statusTabName'),
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
          itemCount: categories.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: itemExtent,
          ),
          itemBuilder: (context, index) {
            final category = categories[index];
            final count = _countFor(category);
            final isAll = category == FormIVSelectionScreen.allFilterLabel;
            final transCategory = TranslationHelper.translate(
                context, labels[category] ?? category);

            return CategoryGridCard(
              category: transCategory,
              rawCategory: category,
              icon: isAll ? Icons.ballot_outlined : _iconForCategory(category),
              count: count,
              isAll: isAll,
              focusNode: keyboardController?.focusNodeFor(index),
              onTap: () => onCategorySelected(category),
            );
          },
        );
      },
    );
  }
}

/// Compact category card (icon, name, case count, chevron), also used by
/// the dashboard sub-tab screens.
class CategoryGridCard extends StatefulWidget {
  const CategoryGridCard({
    super.key,
    required this.category,
    this.rawCategory,
    required this.icon,
    required this.count,
    required this.isAll,
    required this.onTap,
    this.showCount = true,
    this.focusNode,
  });

  final String category;
  final String? rawCategory;
  final IconData icon;
  final int count;
  final bool isAll;
  final VoidCallback onTap;

  /// False for a tab whose cases are not counted here (another module).
  final bool showCount;
  final FocusNode? focusNode;

  @override
  State<CategoryGridCard> createState() => CategoryGridCardState();
}

class CategoryGridCardState extends State<CategoryGridCard> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final hasCases = widget.count > 0;
    final isActive = _hovered || _focused;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? AppColors.navyMid : const Color(0xFFE2E8F0),
            width: isActive ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isActive
                  ? AppColors.navyMid.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.03),
              blurRadius: isActive ? 10 : 3,
              offset: Offset(0, isActive ? 3 : 1),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            focusNode: widget.focusNode,
            onFocusChange: (focused) => setState(() => _focused = focused),
            onTap: () {
              widget.onTap();
            },
            borderRadius: BorderRadius.circular(12),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final badgeBg = widget.isAll || hasCases
                    ? AppColors.navyMid.withValues(alpha: 0.08)
                    : const Color(0xFFF1F5F9);
                final badgeFg = widget.isAll || hasCases
                    ? AppColors.navyMid
                    : AppColors.lightSubText;
                final iconKey = widget.isAll
                    ? 'all'
                    : (widget.rawCategory ?? widget.category);
                final isCompact = constraints.maxWidth < 135;
                if (isCompact) {
                  return Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        CategoryIconHelper.buildCardBadge(
                          iconKey,
                          maxHeight: constraints.maxHeight,
                          iconColor: badgeFg,
                          backgroundColor: badgeBg,
                          verticalPadding: 42,
                          minBoxSize: 30,
                          maxBoxSize: 38,
                          borderRadius: 9,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          widget.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.poppins(
                            fontSize: 12.0,
                            fontWeight: FontWeight.w600,
                            color: AppColors.navyDark,
                            height: 1.15,
                          ),
                        ),
                        if (widget.showCount) ...[
                          const SizedBox(height: 1),
                          Text(
                            widget.count == 1
                                ? '1 case'
                                : '${widget.count} cases',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              color: hasCases
                                  ? AppColors.navyMid
                                  : AppColors.lightSubText,
                              fontWeight:
                                  hasCases ? FontWeight.w600 : FontWeight.w400,
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                }

                return Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      CategoryIconHelper.buildCardBadge(
                        iconKey,
                        maxHeight: constraints.maxHeight,
                        iconColor: badgeFg,
                        backgroundColor: badgeBg,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              widget.category,
                              maxLines: 2,
                              softWrap: true,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.poppins(
                                fontSize: 12.0,
                                fontWeight: FontWeight.w600,
                                color: AppColors.navyDark,
                                height: 1.18,
                              ),
                            ),
                            if (widget.showCount) ...[
                              const SizedBox(height: 2),
                              Text(
                                widget.count == 1
                                    ? '1 case'
                                    : '${widget.count} cases',
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  color: hasCases
                                      ? AppColors.navyMid
                                      : AppColors.lightSubText,
                                  fontWeight: hasCases
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: _hovered
                            ? AppColors.navyMid
                            : const Color(0xFFCBD5E1),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

typedef _FormIVCaseCard = FormIVCaseCard;

class FormIVCaseCard extends StatefulWidget {
  const FormIVCaseCard({
    super.key,
    required this.record,
    required this.onEdit,
    required this.onView,
    this.readOnly = false,
    this.selectedCategory,
    this.onChargeSheetSubmitted,
  });

  final ModuleRecord record;
  final VoidCallback onEdit;
  final VoidCallback onView;
  final bool readOnly;
  final String? selectedCategory;
  final VoidCallback? onChargeSheetSubmitted;

  @override
  State<FormIVCaseCard> createState() => _FormIVCaseCardState();
}

class _FormIVCaseCardState extends State<FormIVCaseCard> {
  /// Read-only when the screen is, or when the signed-in officer did not
  /// create this case: only the creator may edit, dispose or delete it.
  bool get _readOnly =>
      widget.readOnly ||
      !PoliceRbacHelper.canEditRecord(
        widget.record,
        Provider.of<AuthProvider>(context, listen: false),
      );

  Color _statusColor(String status) {
    switch (status) {
      case 'Open':
        return AppColors.warningOrange;
      case 'Active':
        return AppColors.infoBlue;
      case 'Resolved':
        return AppColors.successGreen;
      case 'Closed':
        return const Color(0xFF607D8B);
      default:
        return AppColors.lightSubText;
    }
  }

  Map<String, dynamic> _getDoc(ModuleRecord record) {
    if (record.extraFields[kCommonFormExtraFieldsKey] is Map) {
      return Map<String, dynamic>.from(
        record.extraFields[kCommonFormExtraFieldsKey] as Map,
      );
    }
    return record.extraFields;
  }

  String _getCrNo(ModuleRecord record, Map<String, dynamic> doc) {
    if (record.caseNumber.trim().isNotEmpty) {
      return record.caseNumber.trim();
    }
    final cr = doc['crNo']?.toString().trim();
    if (cr != null && cr.isNotEmpty) return cr;
    final parts = record.title.split('—');
    if (parts.length > 1 && parts.last.trim().isNotEmpty) {
      return parts.last.trim();
    }
    return record.title.isNotEmpty ? record.title : '—';
  }

  String _getSectionAct(ModuleRecord record, Map<String, dynamic> doc) {
    final charges = doc['charges'] ?? record.extraFields['charges'];
    if (charges is Map && charges.isNotEmpty) {
      final parts = <String>[];
      for (final val in charges.values) {
        if (val is Map) {
          final act = val['act']?.toString().trim() ?? '';
          final sections = val['sections'];
          String secStr = '';
          if (sections is List && sections.isNotEmpty) {
            secStr = sections
                .map((s) => s.toString().trim())
                .where((s) => s.isNotEmpty && s != '{}' && s != '[]')
                .join(', ');
          }
          if (secStr.isNotEmpty && act.isNotEmpty) {
            parts.add('$act $secStr');
          } else if (secStr.isNotEmpty) {
            parts.add(secStr);
          } else if (act.isNotEmpty) {
            parts.add(act);
          }
        } else if (val is String) {
          final s = val.trim();
          if (s.isNotEmpty && s != '{}' && s != '[]') {
            parts.add(s);
          }
        }
      }
      if (parts.isNotEmpty) {
        return parts.join(' | ');
      }
    }

    for (final key in [
      'bnsSection',
      'kalam',
      'sections',
      'act',
      'ipc_sections',
      'section',
    ]) {
      final val = doc[key] ?? record.extraFields[key];
      if (val != null) {
        final s = val.toString().trim();
        if (s.isNotEmpty && s != '{}' && s != '[]') {
          return s;
        }
      }
    }

    return '—';
  }

  String _getNameOfAccused(ModuleRecord record, Map<String, dynamic> doc) {
    if (record.accused.trim().isNotEmpty) {
      return record.accused.trim();
    }
    if (doc['isUnknownUntraced'] == true) {
      return 'Unknown / Untraced';
    }

    final names = <String>{};
    if (doc['allAccusedNames'] is List) {
      for (final n in doc['allAccusedNames']) {
        if (n is String && n.trim().isNotEmpty) names.add(n.trim());
      }
    }

    void addFromList(dynamic list, String key) {
      if (list is List) {
        for (final item in list) {
          if (item is Map && item[key] != null) {
            final n = item[key].toString().trim();
            if (n.isNotEmpty) names.add(n);
          }
        }
      }
    }

    addFromList(doc['accused'], 'name');
    addFromList(doc['suspectedAccused'], 'name');
    addFromList(doc['arrestRelease'], 'accusedName');

    if (names.isNotEmpty) return names.join(', ');

    for (final key in [
      'accusedName',
      'm1AccusedName',
      'm_accusedName',
      'eArrestedName',
      'accusedNameAddress',
    ]) {
      final val = doc[key] ?? record.extraFields[key];
      if (val != null && val.toString().trim().isNotEmpty) {
        return val.toString().trim();
      }
    }
    return '—';
  }

  String _getCrimeDate(ModuleRecord record, Map<String, dynamic> doc) {
    final regDate = doc['regDate']?.toString().trim();
    if (regDate != null && regDate.isNotEmpty) {
      return regDate;
    }
    try {
      return DateFormat('dd/MM/yyyy').format(record.incidentDate);
    } catch (_) {
      return DateFormat('dd MMM yyyy').format(record.incidentDate);
    }
  }

  String _getOfficerOrLocation(ModuleRecord record, Map<String, dynamic> doc) {
    final officer = record.assignedOfficer.trim();
    if (officer.isNotEmpty && officer != '—' && officer != '-') return officer;

    for (final key in [
      'io_name',
      'investigatingOfficer',
      'assignedOfficer',
      'ioName',
      'officerName',
    ]) {
      final val = doc[key] ?? record.extraFields[key];
      if (val != null && val.toString().trim().isNotEmpty) {
        final s = val.toString().trim();
        if (s != '—' && s != '-') return s;
      }
    }

    final loc = record.location.trim();
    if (loc.isNotEmpty && loc != '—' && loc != '-') return loc;

    for (final key in [
      'policeStation',
      'ps',
      'psName',
      'location',
    ]) {
      final val = doc[key] ?? record.extraFields[key];
      if (val != null && val.toString().trim().isNotEmpty) {
        final s = val.toString().trim();
        if (s != '—' && s != '-') return s;
      }
    }

    return '—';
  }

  Future<void> _showQuickDisposeDialog(
      BuildContext context, ModuleRecord record) async {
    final ccCtrl = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F1FC),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.gavel_rounded,
                        size: 20,
                        color: Color(0xFF1976D2),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            TranslationHelper.translate(
                                context, 'Quick Dispose'),
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyDark,
                            ),
                          ),
                          Text(
                            TranslationHelper.translate(
                              context,
                              'Mark case as disposed with court details',
                            ),
                            style: GoogleFonts.poppins(
                              fontSize: 12.0,
                              color: AppColors.lightSubText,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: AppColors.lightSubText,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  TranslationHelper.translate(
                    context,
                    'CC / ST Number (Optional)',
                  ),
                  style: GoogleFonts.poppins(
                    fontSize: 12.0,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: ccCtrl,
                  style: GoogleFonts.poppins(
                    fontSize: 13.0,
                    color: AppColors.navyDark,
                  ),
                  decoration: InputDecoration(
                    hintText: 'e.g. CC/104/2026',
                    hintStyle: GoogleFonts.poppins(
                      fontSize: 12.0,
                      color: AppColors.lightSubText.withValues(alpha: 0.6),
                    ),
                    filled: true,
                    fillColor: const Color(0xFFF8FAFF),
                    prefixIcon: const Icon(
                      Icons.tag_rounded,
                      size: 18,
                      color: AppColors.navyMid,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(
                        color: Color(0xFF1976D2),
                        width: 1.5,
                      ),
                    ),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Color(0xFFCFD8DC)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        child: Text(
                          TranslationHelper.translate(context, 'Cancel'),
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: AppColors.lightSubText,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.navyMid,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.check_circle_outline_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              TranslationHelper.translate(
                                context,
                                'Dispose Case',
                              ),
                              style: GoogleFonts.poppins(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final ccVal = ccCtrl.text.trim();
    final currentRecord = record;

    final newCourt = Map<String, dynamic>.from(
      (currentRecord.extraFields['court'] is Map)
          ? currentRecord.extraFields['court'] as Map
          : {},
    );
    if (ccVal.isNotEmpty) newCourt['ccStNumber'] = ccVal;

    final newExtra = Map<String, dynamic>.from(currentRecord.extraFields);
    newExtra['court'] = newCourt;
    newExtra['disposedAt'] = DateTime.now().toIso8601String();
    if (ccVal.isNotEmpty) newExtra['disposedCcStNumber'] = ccVal;

    if (newExtra[kCommonFormExtraFieldsKey] is Map) {
      final nested = Map<String, dynamic>.from(
        newExtra[kCommonFormExtraFieldsKey] as Map,
      );
      final nestedCourt = Map<String, dynamic>.from(
        (nested['court'] is Map) ? nested['court'] as Map : {},
      );
      if (ccVal.isNotEmpty) nestedCourt['ccStNumber'] = ccVal;
      nested['court'] = nestedCourt;
      newExtra[kCommonFormExtraFieldsKey] = nested;
    }

    final updatedRecord = currentRecord.copyWith(
      status: 'Disposal',
      extraFields: newExtra,
    );

    await context.read<FormIVProvider>().updateRecord(updatedRecord);
    if (!context.mounted) return;

    widget.onChargeSheetSubmitted?.call();

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        backgroundColor: AppColors.navyDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          side: const BorderSide(color: Color(0xFF1A2D5A), width: 1),
        ),
        content: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(4),
              decoration: const BoxDecoration(
                color: Color(0xFF2E7D32),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 14,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                ccVal.isNotEmpty
                    ? 'Case disposed with CC/ST No. $ccVal'
                    : 'Case marked as disposed',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'UNDO',
          textColor: AppColors.goldPrimary,
          onPressed: () async {
            await context.read<FormIVProvider>().updateRecord(currentRecord);
            widget.onChargeSheetSubmitted?.call();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final doc = _getDoc(record);
    final crNo = _getCrNo(record, doc);
    final sectionAct = _getSectionAct(record, doc);
    final accusedName = _getNameOfAccused(record, doc);
    final crimeDate = _getCrimeDate(record, doc);
    final officerOrLocation = _getOfficerOrLocation(record, doc);

    final rawStatus = record.status.trim();
    final isDisposal = isRecordDisposal(record) ||
        rawStatus.toLowerCase() == 'disposal' ||
        rawStatus.toLowerCase() == 'closed' ||
        rawStatus.toLowerCase() == 'resolved' ||
        rawStatus.toLowerCase() == 'disposed';
    final String displayStatus;
    if (isDisposal) {
      displayStatus = 'Disposal';
    } else if (rawStatus.toLowerCase() == 'detected' ||
        rawStatus.toLowerCase() == 'pending' ||
        rawStatus.toLowerCase() == 'open' ||
        rawStatus.toLowerCase() == 'active' ||
        rawStatus.isEmpty) {
      displayStatus = 'Pending';
    } else {
      displayStatus = rawStatus;
    }

    final Color statusColor = isDisposal
        ? const Color(0xFF2E7D32)
        : (displayStatus == 'Pending'
            ? const Color(0xFFE65100)
            : const Color(0xFF475569));
    final Color statusBg = isDisposal
        ? const Color(0xFFE8F5E9)
        : (displayStatus == 'Pending'
            ? const Color(0xFFFFF3E0)
            : const Color(0xFFF8FAFC));
    final Color statusBorder = isDisposal
        ? const Color(0xFFA5D6A7)
        : (displayStatus == 'Pending'
            ? const Color(0xFFFFCC80)
            : const Color(0xFFCBD5E1));

    final categoryLabel = record.subCategory?.trim().isNotEmpty == true
        ? TranslationHelper.translate(context, record.subCategory!.trim())
        : TranslationHelper.translate(
            context,
            record.firestoreCategoryDisplayName,
          );

    final double actionsWidth = _readOnly ? 76.0 : 160.0;

    Widget buildActionButtons() {
      return SizedBox(
        width: actionsWidth,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          mainAxisSize: MainAxisSize.max,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (!_readOnly && !isDisposal) ...[
              _buildCompactActionButton(
                icon: Icons.fact_check_outlined,
                label: 'Dispose',
                color: const Color(0xFF2E7D32),
                width: 40,
                onTap: () => _showQuickDisposeDialog(context, record),
              ),
              const SizedBox(width: 4),
            ],
            if (!_readOnly) ...[
              _buildCompactActionButton(
                icon: Icons.edit_outlined,
                label: 'Edit',
                color: AppColors.navyDark,
                width: 36,
                onTap: widget.onEdit,
              ),
              const SizedBox(width: 4),
            ],
            _buildCompactActionButton(
              icon: Icons.visibility_outlined,
              label: 'View',
              color: AppColors.navyDark,
              width: 36,
              onTap: widget.onView,
            ),
            const SizedBox(width: 4),
            _buildCompactActionButton(
              icon: Icons.picture_as_pdf_outlined,
              label: 'PDF',
              color: AppColors.navyDark,
              width: 36,
              onTap: () => CaseReportPdfHelper.download(context, record),
            ),
          ],
        ),
      );
    }

    final bool isSpecificCategory = widget.selectedCategory != null &&
        widget.selectedCategory != FormIVSelectionScreen.allFilterLabel &&
        widget.selectedCategory!.trim().isNotEmpty;
    Widget buildDetailsRow(bool isExpandedMode) {
      final bool showCategory = isExpandedMode || !isSpecificCategory;
      final divMargin = isExpandedMode ? 5.0 : 3.0;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // 1. Identification: CR No. Badge
          Container(
            height: 35,
            width: isExpandedMode ? 100 : 80,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  TranslationHelper.translate(context, 'CR No.'),
                  style: GoogleFonts.poppins(
                    fontSize: 9.0,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                    height: 1.0,
                  ),
                ),
                const SizedBox(height: 1.5),
                Tooltip(
                  message: crNo,
                  child: Text(
                    crNo,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 11.0,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                      height: 1.0,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Category Badge (always shown on desktop; on compact only when not filtered)
          if (showCategory) ...[
            const SizedBox(width: 5),
            Container(
              height: 35,
              width: isExpandedMode ? 175 : 135,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    TranslationHelper.translate(context, 'Category'),
                    style: GoogleFonts.poppins(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF64748B),
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Tooltip(
                    message: categoryLabel.isNotEmpty ? categoryLabel : '—',
                    child: Text(
                      categoryLabel.isNotEmpty ? categoryLabel : '—',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 10.0,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navyDark,
                        height: 1.0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          _buildDivider(margin: divMargin),

          // 3. Section / Act (flex: 1 on desktop, width 95 on mobile)
          isExpandedMode
              ? Expanded(
                  flex: 1,
                  child: _buildFieldColumn(
                    context: context,
                    label: 'Section / Act',
                    value: (sectionAct.isEmpty || sectionAct == '-')
                        ? '—'
                        : sectionAct,
                    icon: Icons.gavel_rounded,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  width: 95,
                  label: 'Section / Act',
                  value: (sectionAct.isEmpty || sectionAct == '-')
                      ? '—'
                      : sectionAct,
                  icon: Icons.gavel_rounded,
                ),

          _buildDivider(margin: divMargin),

          // 4. Name of Accused (flex: 1 on desktop, width 125 on mobile)
          isExpandedMode
              ? Expanded(
                  flex: 1,
                  child: _buildFieldColumn(
                    context: context,
                    label: 'Accused Name',
                    value: (accusedName.isEmpty || accusedName == '-')
                        ? '—'
                        : accusedName,
                    icon: Icons.person_outline_rounded,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  width: 125,
                  label: 'Accused Name',
                  value: (accusedName.isEmpty || accusedName == '-')
                      ? '—'
                      : accusedName,
                  icon: Icons.person_outline_rounded,
                ),

          _buildDivider(margin: divMargin),

          // 5. Officer / Location (flex: 2 on desktop, width 125 on mobile)
          isExpandedMode
              ? Expanded(
                  flex: 2,
                  child: _buildFieldColumn(
                    context: context,
                    label: 'Officer / Location',
                    value: officerOrLocation,
                    icon: Icons.badge_outlined,
                  ),
                )
              : _buildFieldColumn(
                  context: context,
                  width: 125,
                  label: 'Officer / Location',
                  value: officerOrLocation,
                  icon: Icons.badge_outlined,
                ),

          _buildDivider(margin: divMargin),

          // 6. Crime Date (fixed width: 92 on desktop, 82 on mobile)
          SizedBox(
            width: isExpandedMode ? 92 : 82,
            child: _buildFieldColumn(
              context: context,
              label: 'Crime Date',
              value: (crimeDate.isEmpty || crimeDate == '-') ? '—' : crimeDate,
              icon: Icons.calendar_today_outlined,
            ),
          ),

          _buildDivider(margin: divMargin),

          // 6. Status Badge (Disposal / Pending in last before actions)
          Container(
            height: 32,
            width: isExpandedMode ? 95 : 80,
            padding: EdgeInsets.symmetric(
              horizontal: isExpandedMode ? 8 : 5,
              vertical: 2,
            ),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: statusBg,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusBorder),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 5.5,
                  height: 5.5,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4.5),
                Flexible(
                  child: Tooltip(
                    message: displayStatus,
                    child: Text(
                      TranslationHelper.translate(context, displayStatus),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 10.0,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                        height: 1.0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          _buildDivider(margin: divMargin),

          // 7. Action buttons scrollable with the card at the end
          buildActionButtons(),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color(0xFFCBD5E1),
          width: 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 3,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header Row: Fully scrollable with action buttons at the end on compact screens
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 10,
              vertical: 5,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 1020;
                if (isWide) {
                  return buildDetailsRow(true);
                }
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: buildDetailsRow(false),
                );
              },
            ),
          ),
          // Expanded details drawer showing all form fields & highlights
          /* if (_expanded) ...[
                const Divider(height: 1, color: Color(0xFFE2E8F0)),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Header of details drawer
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F1FC),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.subject_rounded,
                              size: 15,
                              color: Color(0xFF1D4ED8),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            TranslationHelper.translate(
                              context,
                              'Case Details & Full Record',
                            ),
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyDark,
                            ),
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: () => setState(() => _expanded = false),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    TranslationHelper.translate(
                                      context,
                                      'Close',
                                    ),
                                    style: GoogleFonts.poppins(
                                      fontSize: 12.0,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF64748B),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  const Icon(
                                    Icons.keyboard_arrow_up_rounded,
                                    size: 16,
                                    color: Color(0xFF64748B),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Quick summary highlights
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final isWide = constraints.maxWidth >= 720;
                            if (!isWide) {
                              return Wrap(
                                spacing: 20,
                                runSpacing: 10,
                                children: [
                                  _buildDetailInfoItem(
                                    icon: Icons.local_police_outlined,
                                    label: 'Police Station',
                                    value: station.isNotEmpty ? station : '—',
                                  ),
                                  _buildDetailInfoItem(
                                    icon: Icons.person_pin_circle_outlined,
                                    label: 'Complainant',
                                    value: complainant.isNotEmpty
                                        ? complainant
                                        : '—',
                                  ),
                                  _buildDetailInfoItem(
                                    icon: Icons.badge_outlined,
                                    label: 'Investigating Officer',
                                    value: ioName.isNotEmpty ? ioName : '—',
                                  ),
                                  _buildDetailInfoItem(
                                    icon: Icons.place_outlined,
                                    label: 'Crime Spot',
                                    value: spotVillage.isNotEmpty
                                        ? spotVillage
                                        : '—',
                                  ),
                                  _buildDetailInfoItem(
                                    icon: Icons.event_note_outlined,
                                    label: 'Registration Date',
                                    value: DateFormat(
                                      'dd/MM/yyyy, hh:mm a',
                                    ).format(record.createdAt),
                                  ),
                                ],
                              );
                            }
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: _buildDetailInfoItem(
                                    icon: Icons.local_police_outlined,
                                    label: 'Police Station',
                                    value: station.isNotEmpty ? station : '—',
                                  ),
                                ),
                                _summaryDivider(),
                                Expanded(
                                  child: _buildDetailInfoItem(
                                    icon: Icons.person_pin_circle_outlined,
                                    label: 'Complainant',
                                    value: complainant.isNotEmpty
                                        ? complainant
                                        : '—',
                                  ),
                                ),
                                _summaryDivider(),
                                Expanded(
                                  child: _buildDetailInfoItem(
                                    icon: Icons.badge_outlined,
                                    label: 'Investigating Officer',
                                    value: ioName.isNotEmpty ? ioName : '—',
                                  ),
                                ),
                                _summaryDivider(),
                                Expanded(
                                  child: _buildDetailInfoItem(
                                    icon: Icons.place_outlined,
                                    label: 'Crime Spot',
                                    value: spotVillage.isNotEmpty
                                        ? spotVillage
                                        : '—',
                                  ),
                                ),
                                _summaryDivider(),
                                Expanded(
                                  child: _buildDetailInfoItem(
                                    icon: Icons.event_note_outlined,
                                    label: 'Registration Date',
                                    value: DateFormat(
                                      'dd/MM/yyyy, hh:mm a',
                                    ).format(record.createdAt),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Full Document View
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: commonFormMap != null
                            ? CommonFormDocumentView(
                                commonMap: commonFormMap,
                                extraMap: extraSansCommon,
                                record: record,
                                readOnly: _readOnly,
                                onChargeSheetSubmitted:
                                    widget.onChargeSheetSubmitted,
                              )
                            : ModuleRecordDynamicDocumentView(
                                record: record,
                                moduleLabel: categoryLabel,
                              ),
                      ),
                      const SizedBox(height: 12),

                      // Bottom action bar inside expanded panel
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          if (!_readOnly) ...[
                            FilledButton.icon(
                              onPressed: widget.onEdit,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.navyMid,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 9,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              icon: const Icon(Icons.edit_rounded, size: 15),
                              label: Text(
                                TranslationHelper.translate(
                                  context,
                                  'Edit Case',
                                ),
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          OutlinedButton.icon(
                            onPressed: widget.onView,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.navyDark,
                              side: const BorderSide(color: Color(0xFFCBD5E1)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 15,
                            ),
                            label: Text(
                              TranslationHelper.translate(
                                context,
                                'Full View',
                              ),
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => CaseReportPdfHelper.download(context, record),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFC53030),
                              side: const BorderSide(color: Color(0xFFFEB2B2)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            icon: const Icon(
                              Icons.picture_as_pdf_rounded,
                              size: 15,
                            ),
                            label: Text(
                              TranslationHelper.translate(
                                context,
                                'Download PDF',
                              ),
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ], */
        ],
      ),
    );
  }

  Widget _buildDivider({double margin = 5}) {
    return Container(
      width: 1,
      height: 22,
      margin: EdgeInsets.symmetric(horizontal: margin),
      color: const Color(0xFFE2E8F0),
    );
  }

  Widget _buildFieldColumn({
    required BuildContext context,
    required String label,
    required String value,
    IconData? icon,
    Color? iconColor,
    Color? valueColor,
    VoidCallback? onTap,
    double? width,
  }) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon,
                  size: 11.5, color: iconColor ?? const Color(0xFF64748B)),
              const SizedBox(width: 3.5),
            ],
            Flexible(
              child: Text(
                TranslationHelper.translate(context, label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 10.0,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF64748B),
                  height: 1.1,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Tooltip(
          message: value,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor ?? const Color(0xFF0F172A),
              height: 1.1,
            ),
          ),
        ),
      ],
    );

    final wrapped =
        width != null ? SizedBox(width: width, child: content) : content;

    if (onTap != null) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: wrapped,
      );
    }
    return wrapped;
  }

  Widget _buildCompactActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
    double? width,
  }) {
    final fg = color ?? AppColors.navyDark;
    return Tooltip(
      message: TranslationHelper.translate(context, label),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 35,
          width: width ?? 36,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFCBD5E1), width: 1.0),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 13, color: fg),
              const SizedBox(height: 1.0),
              Text(
                TranslationHelper.translate(context, label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 8.0,
                  fontWeight: FontWeight.w600,
                  color: fg,
                  height: 1.0,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileCompactHeader({
    required String crNo,
    required String categoryLabel,
    required String sectionAct,
    required String accusedName,
    required String crimeDate,
    required Color statusColor,
    required ModuleRecord record,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'CR ',
                    style: GoogleFonts.poppins(
                      fontSize: 10.0,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                  Text(
                    crNo,
                    style: GoogleFonts.poppins(
                      fontSize: 12.0,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                ],
              ),
            ),
            if (categoryLabel.isNotEmpty) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFCBD5E1)),
                ),
                child: Text(
                  categoryLabel,
                  style: GoogleFonts.poppins(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                ),
              ),
            ],
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: statusColor.withValues(alpha: 0.35)),
              ),
              child: Builder(
                builder: (context) {
                  final raw = record.status.trim();
                  final label =
                      raw.toLowerCase() == 'detected' ? 'Pending' : raw;
                  return Text(
                    TranslationHelper.translate(context, label),
                    style: GoogleFonts.poppins(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                'Sec: $sectionAct',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  color: const Color(0xFF475569),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Accused: $accusedName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0F172A),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              crimeDate,
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: const Color(0xFF64748B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (!_readOnly) ...[
              _buildCompactActionButton(
                icon: Icons.edit_outlined,
                label: 'Edit',
                onTap: widget.onEdit,
              ),
              const SizedBox(width: 6),
            ],
            _buildCompactActionButton(
              icon: Icons.visibility_outlined,
              label: 'View',
              onTap: widget.onView,
            ),
            const SizedBox(width: 6),
            _buildCompactActionButton(
              icon: Icons.picture_as_pdf_outlined,
              label: 'PDF',
              onTap: () => CaseReportPdfHelper.download(context, record),
            ),
          ],
        ),
      ],
    );
  }
}

typedef _EmptyCasesState = FormIVEmptyCasesState;

class FormIVEmptyCasesState extends StatelessWidget {
  const FormIVEmptyCasesState({
    super.key,
    required this.category,
    required this.readOnly,
    this.statusTab = FormIVStatusTab.total,
    this.onNewCase,
    this.selectedDateRange,
    this.onClearDateFilter,
  });

  final String category;
  final bool readOnly;
  final FormIVStatusTab statusTab;
  final VoidCallback? onNewCase;
  final DateTimeRange? selectedDateRange;
  final VoidCallback? onClearDateFilter;

  @override
  Widget build(BuildContext context) {
    final isAll = category == FormIVSelectionScreen.allFilterLabel;
    final transCategory = TranslationHelper.translate(context, category);

    String statusLabel = '';
    if (statusTab == FormIVStatusTab.pending) {
      statusLabel = '${TranslationHelper.translate(context, 'pending')} ';
    } else if (statusTab == FormIVStatusTab.disposal) {
      statusLabel = '${TranslationHelper.translate(context, 'disposed')} ';
    }

    final hasDateFilter = selectedDateRange != null;
    final titleText = hasDateFilter
        ? (isAll
            ? TranslationHelper.translate(
                context,
                'No Form I-V cases in selected date range',
              )
            : '${TranslationHelper.translate(context, 'No')} $statusLabel$transCategory ${TranslationHelper.translate(context, 'cases in date range')}')
        : (isAll
            ? (statusTab == FormIVStatusTab.total
                ? TranslationHelper.translate(
                    context,
                    'No Form I-V cases yet',
                  )
                : '${TranslationHelper.translate(context, 'No')} $statusLabel${TranslationHelper.translate(context, 'Form I-V cases yet')}')
            : '${TranslationHelper.translate(context, 'No')} $statusLabel$transCategory ${TranslationHelper.translate(context, 'cases yet')}');

    final descText = hasDateFilter
        ? TranslationHelper.translate(
            context,
            'Try clearing or expanding the date filter to see more cases.',
          )
        : (readOnly
            ? TranslationHelper.translate(
                context,
                'Cases will appear here once registered.',
              )
            : TranslationHelper.translate(
                context,
                'Tap New Case to register the first case.',
              ));

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              hasDateFilter
                  ? Icons.event_busy_rounded
                  : Icons.folder_open_rounded,
              size: 72,
              color: Colors.grey.shade300,
            ),
            const SizedBox(height: 16),
            Text(
              titleText,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.lightSubText,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              descText,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: AppColors.lightSubText,
              ),
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                if (hasDateFilter && onClearDateFilter != null)
                  OutlinedButton.icon(
                    onPressed: onClearDateFilter,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF1976D2),
                      side: const BorderSide(color: Color(0xFF1976D2)),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      TranslationHelper.translate(context, 'Clear Date Filter'),
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
