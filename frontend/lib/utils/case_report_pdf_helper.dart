import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../modules/core/models/base_record.dart';
import '../providers/auth_provider.dart';
import '../services/case_service.dart';
import '../theme/app_theme.dart';
import '../utils/police_rbac_helper.dart';
import '../widgets/custom_pdf_preview_dialog.dart';
import '../widgets/dynamic_form/dynamic_form_screen.dart';
import '../widgets/pdf_document_view_screen.dart';

/// View and PDF of a "1 to 5" / Part 6 case, the same way the RTI tab does
/// it: the server builds one report PDF; View shows it read-only (no action
/// buttons) and PDF opens it in the preview dialog to save or share.
class CaseReportPdfHelper {
  CaseReportPdfHelper._();

  static String _tabName(ModuleRecord record) =>
      record.subCategory?.isNotEmpty == true
          ? record.subCategory!
          : record.title;

  static String _docTitle(ModuleRecord record) {
    final cr = record.caseNumber.trim();
    return [_tabName(record), cr]
        .where((x) => x.isNotEmpty && x != '-')
        .join(' - ');
  }

  static void _fail(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.dangerRed),
    );
  }

  static Future<void> view(
    BuildContext context,
    ModuleRecord record, {
    VoidCallback? onEdit,
    bool readOnly = false,
  }) async {
    VoidCallback? effectiveOnEdit = onEdit;
    if (effectiveOnEdit == null && !readOnly) {
      bool canEdit = false;
      try {
        canEdit = PoliceRbacHelper.canEditRecord(
          record,
          context.read<AuthProvider>(),
        );
      } catch (_) {}
      if (canEdit) {
        final tab = _tabName(record);
        effectiveOnEdit = () {
          if (!context.mounted) return;
          Navigator.push(
            context,
            AppTheme.fadeSlideRoute(
              page: DynamicFormScreen(
                categoryId:
                    record.extraFields['categoryId'] ?? record.subCategory,
                moduleLabel: tab,
                moduleKey: record.moduleKey,
                subCategory: tab,
                existingRecord: record,
              ),
            ),
          );
        };
      }
    }
    final bytes = await CaseService().fetchCaseReportPdfBytes(record.id);
    if (!context.mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _fail(context, 'Failed to load case details.');
      return;
    }
    await PdfDocumentViewScreen.open(
      context,
      pdfBytes: bytes,
      moduleName: _tabName(record),
      onEdit: effectiveOnEdit,
    );
  }

  static Future<void> download(BuildContext context, ModuleRecord record,
      {String? report,
      String? title,
      String? generating,
      String? failed}) async {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(generating ?? 'Generating case PDF report...'),
          duration: const Duration(seconds: 2)),
    );
    final bytes =
        await CaseService().fetchCaseReportPdfBytes(record.id, report: report);
    if (!context.mounted) return;
    if (bytes == null || bytes.isEmpty) {
      _fail(context, failed ?? 'Failed to generate PDF report.');
      return;
    }
    final docTitle =
        title != null && title.isNotEmpty ? title : _docTitle(record);
    final bool isNdps = _tabName(record).trim().toUpperCase() == 'NDPS' ||
        record.category.trim().toUpperCase() == 'NDPS' ||
        record.subCategory?.trim().toUpperCase() == 'NDPS';
    await CustomPdfPreviewDialog.show(
      context: context,
      title: docTitle,
      fileName: '${docTitle.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_')}.pdf',
      buildPdf: (_) async => bytes,
      showPrint: !isNdps,
    );
  }
}
