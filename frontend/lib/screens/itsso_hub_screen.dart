import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../services/api_config.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/dynamic_map_pdf.dart';
import '../utils/excel_export_helper.dart';
import '../utils/pdf_unicode_fonts.dart';
import '../widgets/custom_pdf_preview_dialog.dart';
import '../widgets/itsso_cases_table.dart';
import 'itsso_cases_list_screen.dart';

class ItssoHubScreen extends StatefulWidget {
  final String stationName;
  const ItssoHubScreen({super.key, required this.stationName});

  @override
  State<ItssoHubScreen> createState() => _ItssoHubScreenState();
}

class _ItssoHubScreenState extends State<ItssoHubScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<dynamic> caseWiseData = [];
  List<dynamic> timeWiseData = [];
  List<dynamic> ioWiseData = [];

  bool isLoading = true;
  String? error;

  String get baseUrl => ApiConfig.baseUrl;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_handleTabChange);
    fetchAllData();
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    _tabController.dispose();
    super.dispose();
  }

  void _handleTabChange() {
    if (_tabController.indexIsChanging) return;
    setState(() {});
  }

  Future<void> fetchAllData() async {
    setState(() {
      isLoading = true;
      error = null;
    });
    try {
      final apiService = ApiService();

      final caseRes = await apiService.get('$baseUrl/itsso/cases/');
      if (caseRes.isSuccess && caseRes.data != null) {
        var decoded = caseRes.data;
        caseWiseData = decoded is Map ? (decoded['results'] ?? []) : decoded;
      }

      final timeRes = await apiService.get('$baseUrl/itsso/time-wise/');
      if (timeRes.isSuccess && timeRes.data != null) {
        timeWiseData = timeRes.data is List ? timeRes.data : [];
      }

      final ioRes = await apiService.get('$baseUrl/itsso/io-wise/');
      if (ioRes.isSuccess && ioRes.data != null) {
        ioWiseData = ioRes.data is List ? ioRes.data : [];
      }
    } catch (e) {
      debugPrint("Error fetching ITSSO data: $e");
      error = "Failed to load ITSSO data.";
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  Widget _buildEmptyState({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return RefreshIndicator(
      onRefresh: fetchAllData,
      color: AppColors.navyMid,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.of(context).size.height * 0.15),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.navyMid.withValues(alpha: 0.06),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    icon,
                    size: 44,
                    color: AppColors.navyMid.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.navyDark,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    color: AppColors.lightSubText,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _exportExcel() {
    if (caseWiseData.isEmpty) return;
    final headers = [
      'Sr. No.',
      'CR No.',
      'Section/Act',
      'Charge Sheet / CC No.',
      'IO Name',
      'Status',
      'Action'
    ];
    final rows = caseWiseData.asMap().entries.map((entry) {
      final index = entry.key;
      final c = entry.value is Map<String, dynamic>
          ? entry.value as Map<String, dynamic>
          : Map<String, dynamic>.from(entry.value as Map);
      final isGreen =
          c['itsso_status_color']?.toString().toLowerCase() == 'green' ||
              c['itsso_status']?.toString().toLowerCase() == 'chargesheeted';
      return [
        c['sr_no']?.toString() ?? '${index + 1}',
        c['case_number']?.toString() ?? '—',
        ItssoCasesTable.sectionAct(c),
        ItssoCasesTable.chargeSheetInfo(c),
        c['assigned_officer']?.toString() ?? 'Unassigned',
        c['itsso_status']?.toString() ??
            (isGreen ? 'Chargesheeted' : 'Pending'),
        isGreen ? '—' : 'Remind to IO',
      ];
    }).toList();

    ExcelExportHelper.exportTableToCsv(
      headers: headers,
      rows: rows,
      filename: 'ITSSO_Cases_${DateTime.now().millisecondsSinceEpoch}.csv',
    );
  }

  Future<void> _exportPdf() async {
    if (caseWiseData.isEmpty) return;
    final rows = caseWiseData.asMap().entries.map((entry) {
      final index = entry.key;
      final c = entry.value is Map<String, dynamic>
          ? entry.value as Map<String, dynamic>
          : Map<String, dynamic>.from(entry.value as Map);
      final isGreen =
          c['itsso_status_color']?.toString().toLowerCase() == 'green' ||
              c['itsso_status']?.toString().toLowerCase() == 'chargesheeted';
      return {
        'Sr. No.': c['sr_no']?.toString() ?? '${index + 1}',
        'CR No.': c['case_number']?.toString() ?? '—',
        'Section/Act': ItssoCasesTable.sectionAct(c),
        'Charge Sheet / CC No.': ItssoCasesTable.chargeSheetInfo(c),
        'IO Name': c['assigned_officer']?.toString() ?? 'Unassigned',
        'Status': c['itsso_status']?.toString() ??
            (isGreen ? 'Chargesheeted' : 'Pending'),
        'Action': isGreen ? '—' : 'Remind to IO',
      };
    }).toList();

    final theme = await PdfUnicodeFonts.openSansTheme();
    final doc = DynamicMapPdf.buildLandscapeDataTableDocument(
      theme: theme,
      title: 'ITSSO (POCSO) — Case Wise Records',
      rows: rows,
      prependSerial: false,
      columnOrder: const [
        'Sr. No.',
        'CR No.',
        'Section/Act',
        'Charge Sheet / CC No.',
        'IO Name',
        'Status',
        'Action',
      ],
    );

    if (!mounted) return;

    await CustomPdfPreviewDialog.show(
      context: context,
      title: 'ITSSO — Cases',
      fileName: 'ITSSO_Cases_${DateTime.now().millisecondsSinceEpoch}.pdf',
      buildPdf: (_) async => doc.save(),
    );
  }

  Widget _buildCaseWiseTab() {
    if (caseWiseData.isEmpty) {
      return _buildEmptyState(
        title: "No POCSO Cases Found",
        subtitle: "Cases registered under POCSO will appear here",
        icon: Icons.category_outlined,
      );
    }

    return ItssoCasesTable(cases: caseWiseData, onRefresh: fetchAllData);
  }

  Widget _buildTimeWiseTab() {
    if (timeWiseData.isEmpty) {
      return _buildEmptyState(
        title: "No Time Intervals Found",
        subtitle: "Duration-wise breakdown will appear here",
        icon: Icons.schedule_rounded,
      );
    }

    return RefreshIndicator(
      onRefresh: fetchAllData,
      color: AppColors.navyMid,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: timeWiseData.length,
        itemBuilder: (context, index) {
          final item = timeWiseData[index];
          final p = item['period']?.toString() ?? '';
          final count = (item['count'] as num?)?.toInt() ?? 0;

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.push(
                    context,
                    AppTheme.fadeSlideRoute(
                      page: ItssoCasesListScreen(
                        title: 'ITSSO (POCSO) - $p',
                        period: p,
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0F2FA),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.schedule_rounded,
                          color: AppColors.navyMid,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Text(
                          p,
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w600,
                            fontSize: 14.5,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.navyMid.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.navyMid.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Text(
                          '$count ${count == 1 ? 'Case' : 'Cases'}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: AppColors.navyMid,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.lightSubText,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildIOWiseTab() {
    if (ioWiseData.isEmpty) {
      return _buildEmptyState(
        title: "No Officers Found",
        subtitle:
            "POCSO cases mapped to investigating officers will appear here",
        icon: Icons.badge_outlined,
      );
    }

    return RefreshIndicator(
      onRefresh: fetchAllData,
      color: AppColors.navyMid,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: ioWiseData.length,
        itemBuilder: (context, index) {
          final item = ioWiseData[index];
          final ioName = item['io_name']?.toString() ?? 'Unassigned';
          final ioRank = item['io_rank']?.toString() ?? '';
          final stationName = item['station_name']?.toString() ?? '';
          final count =
              (item['itsso_count'] ?? item['count'] as num?)?.toInt() ?? 0;

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.grey.withValues(alpha: 0.2)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () {
                  Navigator.push(
                    context,
                    AppTheme.fadeSlideRoute(
                      page: ItssoCasesListScreen(
                        title: 'ITSSO (POCSO) - $ioName',
                        io: item['io_uid']?.toString() ?? ioName,
                      ),
                    ),
                  );
                },
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.navyDark,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              ioName,
                              style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                                color: AppColors.navyDark,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              ioRank.isNotEmpty || stationName.isNotEmpty
                                  ? '$ioRank • $stationName'
                                  : 'Investigating Officer',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: AppColors.lightSubText,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.navyMid.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: AppColors.navyMid.withValues(alpha: 0.15),
                          ),
                        ),
                        child: Text(
                          '$count ${count == 1 ? 'Case' : 'Cases'}',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: AppColors.navyMid,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: AppColors.lightSubText,
                        size: 22,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 1,
        iconTheme: const IconThemeData(color: AppColors.navyDark),
        title: Text(
          'ITSSO',
          style: GoogleFonts.poppins(
            color: AppColors.navyDark,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        actions: [
          if (_tabController.index == 0 && caseWiseData.isNotEmpty) ...[
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: _exportExcel,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF107C41),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.table_chart_rounded,
                          color: Colors.white, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        'Excel',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: _exportPdf,
                child: Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.navyMid,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.picture_as_pdf_rounded,
                          color: Colors.white, size: 15),
                      const SizedBox(width: 5),
                      Text(
                        'PDF',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              controller: _tabController,
              labelColor: AppColors.navyMid,
              unselectedLabelColor: AppColors.lightSubText,
              indicatorColor: AppColors.navyMid,
              indicatorWeight: 3,
              indicatorSize: TabBarIndicatorSize.label,
              labelStyle: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              unselectedLabelStyle: GoogleFonts.poppins(
                fontWeight: FontWeight.w500,
                fontSize: 13,
              ),
              tabs: const [
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.category_outlined, size: 16),
                      SizedBox(width: 8),
                      Text('Case Wise'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.schedule_rounded, size: 16),
                      SizedBox(width: 8),
                      Text('Time Wise'),
                    ],
                  ),
                ),
                Tab(
                  iconMargin: EdgeInsets.zero,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.badge_outlined, size: 16),
                      SizedBox(width: 8),
                      Text('IO Wise'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: isLoading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.navyMid),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final isNarrow = constraints.maxWidth < 650;
                  return Padding(
                    padding: EdgeInsets.fromLTRB(
                      isNarrow ? 10 : 24,
                      isNarrow ? 8 : 16,
                      isNarrow ? 10 : 24,
                      isNarrow ? 8 : 16,
                    ),
                    child: TabBarView(
                      controller: _tabController,
                      children: [
                        _buildCaseWiseTab(),
                        _buildTimeWiseTab(),
                        _buildIOWiseTab(),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}
