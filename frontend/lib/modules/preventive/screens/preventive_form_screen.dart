// lib/modules/preventive/screens/preventive_form_screen.dart
// Preventive entry and edit screen matching Form 1 to 5 styling.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../../modules/core/models/base_record.dart';
import '../../../providers/auth_provider.dart';
import '../../../services/preventive_service.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/custom_pdf_preview_dialog.dart';
import '../providers/preventive_provider.dart';
import '../utils/preventive_form_pdf.dart';
import '../widgets/preventive_form.dart';

/// The key the form document is saved under, from the database (module_settings preventive / config).
String get kPreventiveFormExtraFieldsKey => PreventiveService().formKey;

class PreventiveFormScreen extends StatefulWidget {
  final dynamic categoryId;
  final String moduleLabel;
  final String? subCategory;
  final ModuleRecord? existingRecord;
  final bool readOnly;

  const PreventiveFormScreen({
    super.key,
    this.categoryId,
    required this.moduleLabel,
    this.subCategory,
    this.existingRecord,
    this.readOnly = false,
  });

  @override
  State<PreventiveFormScreen> createState() => _PreventiveFormScreenState();
}

class _PreventiveFormScreenState extends State<PreventiveFormScreen> {
  final GlobalKey<PreventiveFormState> _formKey =
      GlobalKey<PreventiveFormState>();
  bool _isSaving = false;

  // Every text and default comes from the database (module_settings preventive / config)
  String _tx(String key, [Map<String, String>? args]) =>
      PreventiveService().text(key, args);

  bool get _isEdit => widget.existingRecord != null;

  @override
  void initState() {
    super.initState();
    // The texts come with the configuration: draw again once it is here
    PreventiveService().fetchConfig().then((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      final provider = context.read<PreventiveProvider>();
      final station = auth.activeStation.isNotEmpty
          ? auth.activeStation
          : (auth.stationName.isNotEmpty
              ? auth.stationName
              : (auth.homeStationName.isNotEmpty ? auth.homeStationName : ''));
      if (station.isNotEmpty) {
        provider.setStationId(station, createdBy: auth.uid);
      }

      final existing = widget.existingRecord;
      if (existing != null) {
        final nested = existing.extraFields[kPreventiveFormExtraFieldsKey] ??
            existing.extraFields;
        final form = _formKey.currentState;
        if (form != null && nested is Map) {
          form.hydrateFromDocumentMap(Map<String, dynamic>.from(nested));
        }
      }
    });
  }

  Future<void> _previewPdf() async {
    final form = _formKey.currentState;
    if (form == null) return;

    final doc = form.buildDocumentMap();
    final auth = context.read<AuthProvider>();
    final stationName = _isEdit
        ? widget.existingRecord!.stationName
        : auth.stationName.isNotEmpty
            ? auth.stationName
            : context.read<PreventiveProvider>().stationId;

    final crimeNo = doc['crimeNo']?.toString().trim() ?? '';
    final title = crimeNo.isNotEmpty
        ? _tx('pdf_title', {'crime_no': crimeNo})
        : _tx('pdf_subtitle');

    try {
      await CustomPdfPreviewDialog.show(
        context: context,
        title: title,
        fileName: '${title.replaceAll(' ', '_')}.pdf',
        buildPdf: (format) => PreventiveFormPdfHelper.generatePdf(
          data: doc,
          policeStation: stationName,
          district: auth.district,
          format: format,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tx('pdf_preview_failed', {'error': '$e'})),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _downloadPdf() async {
    final form = _formKey.currentState;
    if (form == null) return;

    final doc = form.buildDocumentMap();
    final auth = context.read<AuthProvider>();
    final stationName = _isEdit
        ? widget.existingRecord!.stationName
        : auth.stationName.isNotEmpty
            ? auth.stationName
            : context.read<PreventiveProvider>().stationId;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tx('pdf_downloading')),
          duration: const Duration(seconds: 2),
          backgroundColor: AppColors.navyMid,
        ),
      );
    }

    try {
      await PreventiveFormPdfHelper.printPdf(
        data: doc,
        policeStation: stationName,
        district: auth.district,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tx('pdf_failed', {'error': '$e'})),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final form = _formKey.currentState;
    if (form == null) return;

    final docMap = form.buildDocumentMap();
    final crimeNo = (docMap['crimeNo']?.toString() ?? '').trim();
    final preventiveNo = (docMap['preventiveNo']?.toString() ?? '').trim();

    if (crimeNo.isEmpty && preventiveNo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tx('need_crime_or_prev_no')),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    final auth = context.read<AuthProvider>();
    final provider = context.read<PreventiveProvider>();

    final stationName = _isEdit && widget.existingRecord!.stationName.isNotEmpty
        ? widget.existingRecord!.stationName
        : auth.activeStation.isNotEmpty
            ? auth.activeStation
            : auth.stationName.isNotEmpty
                ? auth.stationName
                : auth.homeStationName.isNotEmpty
                    ? auth.homeStationName
                    : provider.stationId.isNotEmpty
                        ? provider.stationId
                        : '';

    if (stationName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_tx('no_station')),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    final createdBy = _isEdit && widget.existingRecord!.createdBy.isNotEmpty
        ? widget.existingRecord!.createdBy
        : auth.uid;

    final extra =
        Map<String, dynamic>.from(widget.existingRecord?.extraFields ?? {});
    extra[kPreventiveFormExtraFieldsKey] = docMap;
    extra.addAll(docMap);
    extra['moduleDisplayName'] = widget.moduleLabel;
    extra['lastEditedByUid'] = auth.uid;
    extra['lastEditedByName'] = auth.displayName;
    extra['lastEditedByDesignation'] = auth.designation;
    extra['lastEditedAt'] = DateTime.now().toIso8601String();

    final accusedNames = (docMap['accusedNames']?.toString() ?? '').trim();
    final title = accusedNames.isNotEmpty
        ? (crimeNo.isNotEmpty
            ? _tx('record_title_with_crime',
                {'accused': accusedNames, 'crime_no': crimeNo})
            : accusedNames)
        : (crimeNo.isNotEmpty
            ? _tx('record_title_crime',
                {'crime_no': crimeNo, 'prev_no': preventiveNo})
            : _tx('record_title_prev', {'prev_no': preventiveNo}));

    DateTime incidentDate = DateTime.now();
    final regDateStr = docMap['caseRef']?['regDate']?.toString().trim() ?? '';
    if (regDateStr.isNotEmpty) {
      final parts = regDateStr.split('/');
      if (parts.length == 3) {
        final d = int.tryParse(parts[0]);
        final m = int.tryParse(parts[1]);
        final y = int.tryParse(parts[2]);
        if (d != null && m != null && y != null) {
          try {
            incidentDate = DateTime(y, m, d);
          } catch (_) {}
        }
      }
    }

    final record = ModuleRecord(
      id: _isEdit
          ? widget.existingRecord!.id
          : '${DateTime.now().millisecondsSinceEpoch}',
      moduleKey: provider.moduleKey,
      title: title,
      caseNumber: crimeNo.isNotEmpty ? crimeNo : preventiveNo,
      description: _tx('record_description', {
        'prev_no': docMap['preventiveNo']?.toString() ?? _tx('empty_value'),
        'category': docMap['caseRef']?['crimeCategory']?.toString() ??
            _tx('empty_value'),
        'action': docMap['actionStatus']?.toString() ?? _tx('empty_value'),
      }),
      complainant:
          (docMap['caseRef']?['crimeCategory']?.toString().isNotEmpty ?? false)
              ? docMap['caseRef']!['crimeCategory']!.toString()
              : (auth.displayName.isNotEmpty ? auth.displayName : ''),
      accused: accusedNames,
      location: docMap['assignedOfficer']?.toString() ?? '',
      incidentDate:
          _isEdit ? widget.existingRecord!.incidentDate : incidentDate,
      priority: docMap['priority']?.toString() ??
          PreventiveService().defaults['record_priority']?.toString() ??
          '',
      status: docMap['status']?.toString() ??
          PreventiveService().defaults['record_status']?.toString() ??
          '',
      assignedOfficer:
          docMap['assignedOfficer']?.toString() ?? auth.displayName,
      subCategory: widget.subCategory,
      createdAt: _isEdit ? widget.existingRecord!.createdAt : DateTime.now(),
      extraFields: extra,
      stationName: stationName,
      createdBy: createdBy,
      assignedOfficerUid:
          _isEdit ? widget.existingRecord!.assignedOfficerUid : auth.uid,
    );

    setState(() => _isSaving = true);

    try {
      if (_isEdit) {
        await provider.updateRecord(record);
      } else {
        await provider.addRecord(record);
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(
          _isEdit ? _tx('saved_edit') : _tx('saved_new'),
          style: GoogleFonts.poppins(),
        ),
        backgroundColor: AppColors.successGreen,
      ));
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(_tx('save_failed', {'error': '$e'}),
            style: GoogleFonts.poppins()),
        backgroundColor: AppColors.dangerRed,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.lightBg,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: AppColors.navyDark, size: 20),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.readOnly
                  ? _tx('screen_title_view')
                  : (_isEdit
                      ? _tx('screen_title_edit')
                      : _tx('screen_title_new')),
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.navyDark,
              ),
            ),
            Text(
              _tx('screen_subtitle'),
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: AppColors.lightSubText,
              ),
            ),
          ],
        ),
        actions: [
          if (!widget.readOnly) ...[
            IconButton(
              tooltip: _tx('clear'),
              icon: const Icon(Icons.refresh_rounded,
                  color: AppColors.navyMid, size: 20),
              onPressed: () => _formKey.currentState?.clearForm(),
            ),
            IconButton(
              tooltip: _tx('save_draft'),
              icon: const Icon(Icons.save_as_rounded,
                  color: AppColors.navyMid, size: 20),
              onPressed: () => _formKey.currentState?.saveDraft(),
            ),
          ],
          IconButton(
            tooltip: _tx('pdf_preview'),
            icon: const Icon(Icons.picture_as_pdf_rounded,
                color: AppColors.navyMid, size: 20),
            onPressed: _previewPdf,
          ),
          IconButton(
            tooltip: _tx('generate_pdf'),
            icon: const Icon(Icons.download_rounded,
                color: AppColors.navyMid, size: 20),
            onPressed: _downloadPdf,
          ),
          if (_tx('badge').isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 6, right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.warningOrange.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.auto_awesome_rounded,
                      size: 14, color: AppColors.navyMid),
                  const SizedBox(width: 6),
                  Text(
                    _tx('badge').toUpperCase(),
                    style: GoogleFonts.poppins(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyMid,
                    ),
                  ),
                ],
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: AppColors.lightBorder, height: 1),
        ),
      ),
      body: PreventiveForm(
        key: _formKey,
        categoryId: widget.categoryId ?? widget.subCategory,
        onSave: _submit,
        onExportPdf: _downloadPdf,
        readOnly: widget.readOnly,
        isSaving: _isSaving,
      ),
    );
  }
}
