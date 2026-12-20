import 'package:flutter/material.dart';

import '../../../../core/utils/app_theme.dart';

class AuditReportActionsBar extends StatelessWidget {
  final bool isSaving;
  final bool isCompleted;
  final bool isManager;
  final VoidCallback onSave;
  final VoidCallback onPreview;
  final VoidCallback onExportPdf;
  final VoidCallback onPrint;
  final VoidCallback onCompleteAudit;
  final VoidCallback? onRequestRevision;
  final VoidCallback? onApproveAudit;

  const AuditReportActionsBar({
    super.key,
    required this.isSaving,
    required this.isCompleted,
    this.isManager = false,
    required this.onSave,
    required this.onPreview,
    required this.onExportPdf,
    required this.onPrint,
    required this.onCompleteAudit,
    this.onRequestRevision,
    this.onApproveAudit,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: isSaving ? null : onSave,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('حفظ التقرير'),
              style: _outlinedStyle(AppColors.textPrimary, AppColors.borderStrong),
            ),
            OutlinedButton.icon(
              onPressed: onPreview,
              icon: const Icon(Icons.visibility_outlined, size: 18),
              label: const Text('معاينة التقرير'),
              style: _outlinedStyle(
                AppColors.primaryMaroon,
                AppColors.primaryMaroon,
              ),
            ),
            ElevatedButton.icon(
              onPressed: onExportPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('تصدير PDF'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.goldAccent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 12,
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: onPrint,
              icon: const Icon(Icons.print_outlined, size: 18),
              label: const Text('طباعة'),
              style: _outlinedStyle(
                AppColors.textPrimary,
                AppColors.borderStrong,
              ),
            ),
          ],
        ),
        if (isManager)
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              if (onRequestRevision != null)
                ElevatedButton.icon(
                  onPressed: isSaving ? null : onRequestRevision,
                  icon: const Icon(Icons.rate_review_outlined, size: 18),
                  label: const Text('إرسال ملاحظات (إعادة النظر)'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.dangerRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 13,
                    ),
                  ),
                ),
              if (onApproveAudit != null)
                ElevatedButton.icon(
                  onPressed: isSaving ? null : onApproveAudit,
                  icon: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.verified_outlined, size: 18),
                  label: Text(
                    isCompleted ? 'تمت الموافقة ✓' : 'موافقة وإغلاق المراجعة',
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.successGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 13,
                    ),
                  ),
                ),
            ],
          )
        else
          ElevatedButton.icon(
            onPressed: isSaving ? null : onCompleteAudit,
            icon: isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.send_outlined, size: 18),
            label: Text(isSaving ? 'جاري الحفظ والإرسال...' : 'حفظ وإرسال للمدير'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryMaroon,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
            ),
          ),
      ],
    );
  }

  ButtonStyle _outlinedStyle(Color fg, Color border) {
    return OutlinedButton.styleFrom(
      foregroundColor: fg,
      side: BorderSide(color: border),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    );
  }
}
