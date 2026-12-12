// lib/modules/preventive/screens/preventive_view_screen.dart
// Clean, structured read-only layout for Preventive / Istegasha cases.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../modules/core/models/base_record.dart';
import '../../../services/preventive_service.dart';
import '../../../theme/app_theme.dart';
import '../../../utils/module_pdf_helper.dart';
import 'preventive_form_screen.dart';

typedef PreventiveViewScreen = PreventiveDetailViewScreen;

class PreventiveDetailViewScreen extends StatelessWidget {
  final ModuleRecord record;
  final String moduleLabel;

  const PreventiveDetailViewScreen({
    super.key,
    required this.record,
    this.moduleLabel = '',
  });

  // Every text comes from the database (module_settings preventive / config)
  String _tx(String key, [Map<String, String>? args]) =>
      PreventiveService().text(key, args);

  @override
  Widget build(BuildContext context) {
    final extra = Map<String, dynamic>.from(record.extraFields);
    final prevMap = extra[kPreventiveFormExtraFieldsKey] is Map
        ? Map<String, dynamic>.from(extra[kPreventiveFormExtraFieldsKey] as Map)
        : extra;

    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        title: Text(
          record.title.isNotEmpty ? record.title : _tx('view_title'),
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w700,
            fontSize: 16,
            color: AppColors.navyDark,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new,
              size: 18, color: AppColors.navyDark),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          IconButton(
            tooltip: _tx('view_export_pdf'),
            icon: const Icon(Icons.picture_as_pdf_outlined,
                color: AppColors.navyMid),
            onPressed: () => ModulePdfHelper.generatePdf(record),
          ),
          IconButton(
            tooltip: _tx('view_edit'),
            icon: const Icon(Icons.edit_outlined, color: AppColors.navyMid),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => PreventiveFormScreen(
                    moduleLabel: moduleLabel,
                    existingRecord: record,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: PreventiveViewDocumentView(
              record: record,
              prevMap: prevMap,
              moduleLabel: moduleLabel,
            ),
          ),
        ),
      ),
    );
  }
}

/// Embeddable Read-Only Document View for Preventive Records.
class PreventiveViewDocumentView extends StatelessWidget {
  final ModuleRecord record;
  final Map<String, dynamic> prevMap;
  final String moduleLabel;

  const PreventiveViewDocumentView({
    super.key,
    required this.record,
    required this.prevMap,
    this.moduleLabel = '',
  });

  // Every text, compared word and placeholder comes from the database
  // (module_settings preventive / config)
  String _tx(String key, [Map<String, String>? args]) =>
      PreventiveService().text(key, args);
  String _vl(String key) => PreventiveService().value(key);
  String _sm(String key) => PreventiveService().sectionMarathiTitle(key);
  String get _dash => _tx('empty_value');

  // The app's own theme colors, like the other forms
  static const Color _kDark = AppColors.navyDark;
  static const Color _kSec = AppColors.lightSubText;
  static const Color _kTeal = AppColors.navyMid;
  static const Color _kBorder = AppColors.lightBorder;
  static const Color _kCardBg = Colors.white;
  static const Color _kSubtleBg = AppColors.lightBg;

  String _val(dynamic v, {String? fallback}) {
    final empty = fallback ?? _dash;
    if (v == null) return empty;
    final s = v.toString().trim();
    return s.isEmpty ? empty : s;
  }

  @override
  Widget build(BuildContext context) {
    final formMap = (prevMap[kPreventiveFormExtraFieldsKey] is Map)
        ? Map<String, dynamic>.from(
            prevMap[kPreventiveFormExtraFieldsKey] as Map)
        : prevMap;

    final caseRef = (formMap['caseRef'] is Map)
        ? Map<String, dynamic>.from(formMap['caseRef'] as Map)
        : <String, dynamic>{};
    final sections = (formMap['sections'] is Map)
        ? Map<String, dynamic>.from(formMap['sections'] as Map)
        : <String, dynamic>{};
    final accusedList = (formMap['accusedList'] is List)
        ? (formMap['accusedList'] as List)
        : <dynamic>[];
    final istegasha = (formMap['istegasha'] is Map)
        ? Map<String, dynamic>.from(formMap['istegasha'] as Map)
        : <String, dynamic>{};
    final riskAndStatus = (formMap['riskAndStatus'] is Map)
        ? Map<String, dynamic>.from(formMap['riskAndStatus'] as Map)
        : <String, dynamic>{};

    final fallbackCrimeNo =
        record.caseNumber.trim().isNotEmpty ? record.caseNumber : record.title;
    final crimeNo = _val(
      caseRef['crimeNo'] ?? prevMap['crimeNo'] ?? fallbackCrimeNo,
    );
    final regDate = _val(caseRef['regDate'] ?? prevMap['regDate']);
    final crimeCategory = _val(
      caseRef['crimeCategory'] ??
          prevMap['crimeCategory'] ??
          record.subCategory,
    );
    final caseStatus = _val(
      caseRef['caseStatus'] ?? prevMap['caseStatus'] ?? record.status,
    );

    final selectedAct = _val(sections['act'] ?? prevMap['act']);
    final List<String> selectedSectionsList = [];
    if (sections['selectedSections'] is List) {
      selectedSectionsList.addAll(
        (sections['selectedSections'] as List).map((e) => e.toString()),
      );
    } else if (prevMap['selectedSections'] is List) {
      selectedSectionsList.addAll(
        (prevMap['selectedSections'] as List).map((e) => e.toString()),
      );
    }
    final otherSections =
        _val(sections['otherSections'] ?? prevMap['otherSections']);

    final preventiveSectionAct = _val(
      istegasha['preventiveSectionAct'] ??
          prevMap['preventiveSectionAct'] ??
          prevMap['preventiveSecAct'] ??
          record.extraFields['preventiveSectionAct'] ??
          record.extraFields['preventiveSecAct'] ??
          istegasha['act'] ??
          prevMap['act'],
    );
    final preventiveNo = _val(
      istegasha['preventiveNo'] ??
          prevMap['preventiveNo'] ??
          record.extraFields['preventiveNo'],
    );
    final preventiveDate = _val(
      istegasha['preventiveDate'] ?? prevMap['preventiveDate'],
    );
    final outwardNo = _val(istegasha['outwardNo'] ?? prevMap['outwardNo']);
    final ioName = _val(
      istegasha['ioName'] ?? prevMap['ioName'] ?? record.assignedOfficer,
    );

    final riskFlag = _val(
      riskAndStatus['riskFlag'] ?? prevMap['riskFlag'] ?? record.priority,
    );
    final actionStatus = _val(
      riskAndStatus['actionStatus'] ??
          prevMap['actionStatus'] ??
          prevMap['status'],
    );
    final remarks = _val(
        riskAndStatus['remarks'] ?? prevMap['remarks'] ?? record.description);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Top Status Badges Card ──────────────────────────────────────────
        _buildStatusHeaderCard(riskFlag, actionStatus),
        const SizedBox(height: 16),

        // ── 1. Case & Crime Reference ───────────────────────────────────────
        _buildCard(
          title: _tx('view_section_case'),
          marathiTitle: _sm('case_ref'),
          icon: Icons.folder_copy_rounded,
          children: [
            _buildGridRow([
              _FieldData(_tx('view_crime_no'), crimeNo, isBold: true),
              _FieldData(_tx('view_reg_date'), regDate),
            ]),
            _buildDivider(),
            _buildGridRow([
              _FieldData(_tx('view_crime_category'), crimeCategory,
                  isChip: true),
              _FieldData(_tx('view_case_status'), caseStatus,
                  isStatusChip: true),
            ]),
          ],
        ),
        const SizedBox(height: 16),

        // ── 2. Sections & Acts (Filter by Section) ──────────────────────────
        _buildCard(
          title: _tx('view_section_sections'),
          marathiTitle: _sm('sections'),
          icon: Icons.gavel_rounded,
          children: [
            _buildField(_tx('view_primary_act'), selectedAct, isBold: true),
            if (selectedSectionsList.isNotEmpty) ...[
              const SizedBox(height: 10),
              _buildSectionsBadgeWrap(selectedAct, selectedSectionsList),
            ],
            if (otherSections != _dash) ...[
              _buildDivider(),
              _buildField(_tx('view_other_sections'), otherSections),
            ],
          ],
        ),
        const SizedBox(height: 16),

        // ── 3. Accused Name(s) & Preventive Action Details ──────────────────
        _buildCard(
          title: _tx('view_section_accused'),
          marathiTitle: _sm('accused_view'),
          icon: Icons.people_alt_rounded,
          children: [
            if (accusedList.isNotEmpty) ...[
              for (int i = 0; i < accusedList.length; i++)
                _buildAccusedItem(i + 1, accusedList[i]),
            ] else ...[
              _buildField(
                _tx('view_accused_names'),
                _val(
                  record.extraFields['accusedNames'] ??
                      record.extraFields['accused'] ??
                      _dash,
                ),
                isBold: true,
              ),
            ],
          ],
        ),
        const SizedBox(height: 16),

        // ── 4. Preventive / Istegasha Details ───────────────────────────────
        _buildCard(
          title: _tx('view_section_istegasha'),
          marathiTitle: _sm('istegasha'),
          icon: Icons.shield_outlined,
          children: [
            _buildGridRow([
              _FieldData(
                _tx('view_prev_section_act'),
                preventiveSectionAct,
                isBold: true,
              ),
              _FieldData(
                _tx('view_prev_no'),
                preventiveNo,
                isBold: true,
              ),
            ]),
            _buildDivider(),
            _buildGridRow([
              _FieldData(_tx('view_prev_date'), preventiveDate),
              _FieldData(_tx('view_outward_no'), outwardNo),
            ]),
            _buildDivider(),
            _buildField(_tx('view_io'), ioName, isBold: true),
          ],
        ),

        // ── 5. Remarks / Action Summary (if available) ──────────────────────
        if (remarks != _dash) ...[
          const SizedBox(height: 16),
          _buildCard(
            title: _tx('view_section_remarks'),
            marathiTitle: _sm('remarks_view'),
            icon: Icons.notes_rounded,
            children: [
              _buildField(_tx('view_action_summary'), remarks),
            ],
          ),
        ],

        const SizedBox(height: 30),
      ],
    );
  }

  // ── Header Status Badges Card ─────────────────────────────────────────────
  Widget _buildStatusHeaderCard(String riskFlag, String actionStatus) {
    final riskBg = _kTeal.withValues(alpha: 0.10);
    const riskBorder = _kTeal;
    const riskText = _kTeal;
    final actionBg = _kTeal.withValues(alpha: 0.10);
    const actionBorder = _kTeal;
    const actionText = _kTeal;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Risk Flag
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _tx('view_risk_flag'),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _kSec,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: riskBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: riskBorder, width: 1.2),
                ),
                child: Text(
                  riskFlag,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: riskText,
                  ),
                ),
              ),
            ],
          ),

          // Action Status
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _tx('view_action_status'),
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: _kSec,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: actionBg,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: actionBorder, width: 1.2),
                ),
                child: Text(
                  actionStatus,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: actionText,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Sections Wrap Badge ───────────────────────────────────────────────────
  Widget _buildSectionsBadgeWrap(String act, List<String> sections) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _tx('view_applied_sections'),
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _kSec,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: sections.map((sec) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: _kTeal.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _kTeal.withValues(alpha: 0.25)),
              ),
              child: Text(
                '$act $sec',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _kTeal,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ── Accused Individual Item Card ──────────────────────────────────────────
  Widget _buildAccusedItem(int index, dynamic item) {
    if (item is! Map) return const SizedBox.shrink();
    final map = Map<String, dynamic>.from(item);
    final name =
        _val(map['name'], fallback: _tx('view_accused_n', {'n': '$index'}));
    final actionType = _val(map['actionType'], fallback: _vl('arrested'));
    final bondTaken = _val(map['bondTaken'], fallback: _vl('no'));
    final bondDetails = _val(map['bondDetails'], fallback: '');

    final isArrested = actionType == _vl('arrested');
    final isNotice = actionType == _vl('notice_issued');
    final isBondYes = bondTaken == _vl('yes');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kSubtleBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _kDark,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  _tx('view_accused_n', {'n': '$index'}),
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  name,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _kDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Action Status Chip
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tx('view_action'),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: _kSec,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: (isArrested || isNotice)
                            ? _kTeal.withValues(alpha: 0.10)
                            : _kSubtleBg,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: (isArrested || isNotice) ? _kTeal : _kBorder,
                        ),
                      ),
                      child: Text(
                        actionType,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: (isArrested || isNotice) ? _kTeal : _kSec,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),

              // Bond Taken Chip
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _tx('view_bond_yn'),
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: _kSec,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isBondYes
                            ? _kTeal.withValues(alpha: 0.10)
                            : _kSubtleBg,
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: isBondYes ? _kTeal : _kBorder,
                        ),
                      ),
                      child: Text(
                        _tx('view_bond_taken', {'value': bondTaken}),
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: isBondYes ? _kTeal : _kSec,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (isBondYes && bondDetails.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              _tx('view_bond_details', {'value': bondDetails}),
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: _kDark,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Card Builder Helper ───────────────────────────────────────────────────
  Widget _buildCard({
    required String title,
    required String marathiTitle,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(10),
                topRight: Radius.circular(10),
              ),
              border: Border(bottom: BorderSide(color: _kBorder)),
            ),
            child: Row(
              children: [
                Icon(icon, size: 17, color: _kTeal),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: title,
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: _kDark,
                          ),
                        ),
                        TextSpan(
                          text: '  ·  $marathiTitle',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: _kSec,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Content
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  // ── Grid & Field Helpers ──────────────────────────────────────────────────
  Widget _buildGridRow(List<_FieldData> fields) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 500) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < fields.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                _buildFieldFromData(fields[i]),
              ],
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (int i = 0; i < fields.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(child: _buildFieldFromData(fields[i])),
            ],
          ],
        );
      },
    );
  }

  Widget _buildFieldFromData(_FieldData data) {
    if (data.isChip) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _kSec,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kTeal.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _kTeal.withValues(alpha: 0.5)),
            ),
            child: Text(
              data.value,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _kTeal,
              ),
            ),
          ),
        ],
      );
    }
    if (data.isStatusChip) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            data.label,
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: _kSec,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _kTeal.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _kTeal.withValues(alpha: 0.5)),
            ),
            child: Text(
              data.value,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _kTeal,
              ),
            ),
          ),
        ],
      );
    }
    return _buildField(data.label, data.value, isBold: data.isBold);
  }

  Widget _buildField(String label, String value, {bool isBold = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: _kSec,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: GoogleFonts.poppins(
            fontSize: 13,
            fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
            color: _kDark,
          ),
        ),
      ],
    );
  }

  Widget _buildDivider() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 12),
      child: Divider(height: 1, color: _kBorder),
    );
  }
}

class _FieldData {
  final String label;
  final String value;
  final bool isBold;
  final bool isChip;
  final bool isStatusChip;

  _FieldData(
    this.label,
    this.value, {
    this.isBold = false,
    this.isChip = false,
    this.isStatusChip = false,
  });
}
