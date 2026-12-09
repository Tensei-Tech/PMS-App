// lib/screens/category_records_screen.dart
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../utils/police_rbac_helper.dart';
import '../providers/module_registry.dart';
import '../modules/core/models/base_record.dart';
import '../theme/app_theme.dart';
import '../utils/pdf_helper.dart';
import '../widgets/keyboard_grid_navigator.dart';
import 'case_form_screen.dart';
import 'case_detail_screen.dart';

class CategoryRecordsScreen extends StatefulWidget {
  final String categoryName;

  const CategoryRecordsScreen({super.key, required this.categoryName});

  @override
  State<CategoryRecordsScreen> createState() => _CategoryRecordsScreenState();
}

class _CategoryRecordsScreenState extends State<CategoryRecordsScreen> {
  final GridKeyboardController _gridKeyboard = GridKeyboardController();
  final ScrollController _gridScroll = ScrollController();

  @override
  void dispose() {
    _gridScroll.dispose();
    _gridKeyboard.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = getProvider(context, widget.categoryName);
    final records = provider.records;

    final width = MediaQuery.of(context).size.width;
    final gridCols = width > 1200 ? 3 : (width > 800 ? 2 : 1);
    _gridKeyboard.updateMetrics(
      itemCount: records.length,
      crossAxisCount: gridCols,
      scrollController: _gridScroll,
      itemExtent: 180,
      mainAxisSpacing: 16,
      topPadding: AppSpacing.lg,
    );

    return Focus(
      skipTraversal: true,
      canRequestFocus: false,
      onKeyEvent: (_, event) => _gridKeyboard.handleKeyEvent(
        event,
        allowEntryFromOutside: true,
        onActivate: (i) {
          if (i >= 0 && i < records.length) {
            Navigator.push(
              context,
              AppTheme.fadeSlideRoute(
                  page: CaseDetailScreen(caseData: records[i])),
            );
          }
        },
      ),
      child: Scaffold(
        backgroundColor: AppColors.lightBg,
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: AppColors.navyDark, size: 20),
          ),
          title: Text(
            '${widget.categoryName} Records',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.navyDark,
            ),
          ),
          actions: [
            IconButton(
              onPressed: () {
                Navigator.push(
                  context,
                  AppTheme.fadeSlideRoute(
                      page: CaseFormScreen(categoryName: widget.categoryName)),
                );
              },
              icon: const Icon(Icons.add_circle_rounded,
                  color: AppColors.navyMid),
            ),
          ],
        ),
        body: records.isEmpty
            ? _buildEmptyState()
            : GridView.builder(
                controller: _gridScroll,
                padding: const EdgeInsets.all(AppSpacing.lg),
                itemCount: records.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: gridCols,
                  mainAxisExtent:
                      180, // Approximate height for the unified card
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                ),
                itemBuilder: (context, i) => _buildRecordCard(
                  context,
                  records[i],
                  focusNode: _gridKeyboard.focusNodeFor(i),
                ),
              ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.folder_open_rounded,
              size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(
            'No records found for ${widget.categoryName}',
            style: GoogleFonts.poppins(
              color: AppColors.lightSubText,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordCard(
    BuildContext context,
    ModuleRecord record, {
    FocusNode? focusNode,
  }) {
    final statusColor = record.status == 'Open'
        ? AppColors.warningOrange
        : record.status == 'Active'
            ? AppColors.infoBlue
            : record.status == 'Resolved'
                ? AppColors.successGreen
                : AppColors.lightSubText;

    Widget buildCard(bool focused) {
      return Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(
            color: focused ? AppColors.navyMid : AppColors.lightBorder,
            width: focused ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: focused
                  ? AppColors.navyMid.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.04),
              blurRadius: focused ? 12 : 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            focusNode: focusNode,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => Navigator.push(
              context,
              AppTheme.fadeSlideRoute(page: CaseDetailScreen(caseData: record)),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.infoBlue.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          record.caseNumber,
                          style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: AppColors.infoBlue),
                        ),
                      ),
                      _statusBadge(record.status, statusColor),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    record.title,
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppColors.navyDark,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      record.firestoreCategoryDisplayName,
                      style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.navyDark),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    record.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: AppColors.lightSubText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.person_rounded,
                          size: 14, color: AppColors.lightSubText),
                      const SizedBox(width: 4),
                      Text(record.assignedOfficer,
                          style: GoogleFonts.poppins(
                              fontSize: 11, color: AppColors.lightSubText)),
                      const Spacer(),
                      Text(
                          DateFormat('dd MMM yyyy').format(record.incidentDate),
                          style: GoogleFonts.poppins(
                              fontSize: 11, color: AppColors.lightSubText)),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      if (PoliceRbacHelper.canEditRecord(record,
                          Provider.of<AuthProvider>(context, listen: false)))
                        _actionbtn(context, Icons.edit_note_rounded, 'Edit',
                            AppColors.infoBlue, () {
                          Navigator.push(
                            context,
                            AppTheme.fadeSlideRoute(
                                page: CaseFormScreen(
                                    categoryName: widget.categoryName,
                                    existingCase: record)),
                          );
                        }),
                      _actionbtn(context, Icons.picture_as_pdf_rounded, 'PDF',
                          AppColors.dangerRed, () {
                        PdfHelper.generateCasePdf(record);
                      }),
                      _actionbtn(context, Icons.visibility_rounded, 'View',
                          AppColors.navyDark, () {
                        Navigator.push(
                          context,
                          AppTheme.fadeSlideRoute(
                              page: CaseDetailScreen(caseData: record)),
                        );
                      }),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (focusNode == null) return buildCard(false);
    return ListenableBuilder(
      listenable: focusNode,
      builder: (_, __) => buildCard(focusNode.hasFocus),
    );
  }

  Widget _statusBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        label,
        style: GoogleFonts.poppins(
            fontSize: 10, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }

  Widget _actionbtn(BuildContext context, IconData icon, String label,
      Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.poppins(
                  fontSize: 12, fontWeight: FontWeight.w600, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
