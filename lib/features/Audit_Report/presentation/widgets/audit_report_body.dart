import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/sync/review_workflow_models.dart';
import '../../../../core/sync/review_workflow_service.dart';
import '../../../../core/utils/app_feedback.dart';
import '../../../../core/utils/app_theme.dart';
import '../../../../core/utils/arabic_pdf_service.dart';
import '../../../../core/utils/pdf_actions_helper.dart';
import '../../../../core/widgets/app_sidebar.dart';
import '../../../../core/widgets/field_note_button.dart';
import '../../../../core/widgets/form_header_card.dart';
import '../../../Corrective_Action/domain/usecases/create_corrective_action_usecase.dart';
import '../../../Corrective_Action/domain/usecases/save_corrective_action_usecase.dart';
import '../../../Signin/domain/entities/user_entity.dart';
import '../../domain/entities/audit_report_entity.dart';
import '../cubit/audit_report_cubit.dart';
import '../cubit/audit_report_state.dart';
import 'audit_report_actions_bar.dart';
import 'audit_report_breadcrumb.dart';
import 'audit_report_controllers.dart';
import 'audit_report_fields.dart';
import 'audit_report_metadata_grid.dart';

class AuditReportBody extends StatefulWidget {
  final UserEntity user;
  final VoidCallback onLogout;
  final ValueChanged<SidebarSection> onNavigateSection;
  final CreateCorrectiveActionUseCase createCorrectiveActionUseCase;
  final SaveCorrectiveActionUseCase saveCorrectiveActionUseCase;

  const AuditReportBody({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onNavigateSection,
    required this.createCorrectiveActionUseCase,
    required this.saveCorrectiveActionUseCase,
  });

  @override
  State<AuditReportBody> createState() => _AuditReportBodyState();
}

class _AuditReportBodyState extends State<AuditReportBody> {
  final _formKey = GlobalKey<FormState>();
  final _ctrls = AuditReportControllers();
  Map<String, ReviewNote> _notes = const {};
  int? _notesAuditId;
  bool _isSubmitting = false;

  Future<void> _loadNotesIfNeeded(int? auditId) async {
    if (auditId == null || _notesAuditId == auditId) return;
    _notesAuditId = auditId;
    final loaded = await ReviewWorkflowService.instance.loadNotes(
      auditId,
      'report',
    );
    if (mounted) setState(() => _notes = loaded);
  }

  Future<void> _saveFieldNote(
    AuditReportLoaded loaded,
    String fieldKey,
    String fieldLabel,
    String note,
  ) async {
    final auditId = loaded.audit.id;
    if (auditId == null) return;
    await ReviewWorkflowService.instance.saveFieldNote(
      auditId: auditId,
      auditNumber: loaded.audit.auditNumber,
      pageType: 'report',
      fieldKey: fieldKey,
      fieldLabel: fieldLabel,
      note: note,
      authorName: widget.user.fullName,
    );
    final updated = await ReviewWorkflowService.instance.loadNotes(
      auditId,
      'report',
    );
    if (mounted) setState(() => _notes = updated);
  }

  @override
  void dispose() {
    _ctrls.dispose();
    super.dispose();
  }

  void _push(AuditReportEntity current) =>
      context.read<AuditReportCubit>().updateReport(_ctrls.applyTo(current));

  bool _validateForm() {
    final valid = _formKey.currentState?.validate() ?? false;
    if (!valid) {
      AppFeedback.showError(
        context,
        'يرجى استكمال جميع الحقول المطلوبة في التقرير',
      );
      return false;
    }
    return true;
  }

  Future<AuditReportLoaded?> _saveAndGet() async {
    if (!_validateForm()) return null;
    final saved = await context.read<AuditReportCubit>().save();
    if (!saved || !mounted) return null;
    final st = context.read<AuditReportCubit>().state;
    return st is AuditReportLoaded ? st : null;
  }

  Future<void> _runWorkflowAction({
    required bool validate,
    required Future<void> Function(int auditId) action,
    required String successMessage,
  }) async {
    if (_isSubmitting || (validate && !_validateForm())) return;
    setState(() => _isSubmitting = true);
    try {
      final saved = await context.read<AuditReportCubit>().save();
      if (!saved || !mounted) return;
      final st = context.read<AuditReportCubit>().state;
      final auditId = st is AuditReportLoaded ? st.audit.id : null;
      if (auditId != null) {
        await action(auditId);
      }
      if (!mounted) return;
      AppFeedback.showSuccess(context, successMessage);
      widget.onNavigateSection(SidebarSection.home);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitForReview(AuditReportLoaded loaded) => _runWorkflowAction(
    validate: true,
    action: (id) => ReviewWorkflowService.instance.submitAuditForManager(
      auditId: id,
      auditNumber: loaded.audit.auditNumber,
      processName: loaded.audit.processName,
      senderName: widget.user.fullName,
      wasRevision: loaded.audit.status == 'تحتاج إعادة نظر',
    ),
    successMessage: 'تم حفظ التقرير وإرسال المراجعة للمدير بنجاح',
  );

  Future<void> _requestRevision(AuditReportLoaded loaded) => _runWorkflowAction(
    validate: false,
    action: (id) => ReviewWorkflowService.instance.requestAuditRevision(
      auditId: id,
      auditNumber: loaded.audit.auditNumber,
      processName: loaded.audit.processName,
      auditorUsername: loaded.audit.auditorUsername,
      auditorName: loaded.audit.auditorName,
      managerName: widget.user.fullName,
    ),
    successMessage: 'تم إرسال ملاحظات إعادة النظر للمراجع بنجاح',
  );

  Future<void> _approveAudit(AuditReportLoaded loaded) => _runWorkflowAction(
    validate: true,
    action: (id) => ReviewWorkflowService.instance.approveAndCloseAudit(
      auditId: id,
      auditNumber: loaded.audit.auditNumber,
      processName: loaded.audit.processName,
      auditorUsername: loaded.audit.auditorUsername,
      auditorName: loaded.audit.auditorName,
      managerName: widget.user.fullName,
    ),
    successMessage: 'تمت الموافقة على المراجعة وإغلاقها بنجاح',
  );

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuditReportCubit, AuditReportState>(
      listener: (context, state) {
        if (state is AuditReportLoaded && state.feedbackMessage != null) {
          AppFeedback.showSuccess(context, state.feedbackMessage!);
        }
      },
      builder: (context, state) {
        if (state is AuditReportLoading || state is AuditReportInitial) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state is AuditReportError)
          return Center(child: Text(state.message));

        final loaded = state as AuditReportLoaded;
        _ctrls.hydrateIfNeeded(loaded.report);
        _loadNotesIfNeeded(loaded.audit.id);

        final fileName = '${loaded.audit.auditNumber}_QSE04_F10.pdf';

        return SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AuditReportBreadcrumb(
                    onBackToQuestions: () => Navigator.of(context).pop(),
                    onBackToHome: () =>
                        Navigator.of(context).popUntil((r) => r.isFirst),
                  ),
                  const SizedBox(height: 18),
                  _buildCard(loaded, fileName),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCard(AuditReportLoaded loaded, String fileName) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const FormHeaderCard(
              title: 'تقرير مراجعة جودة',
              formCode: 'QSE:04 / F: 10',
              formDate: '18/8/2018',
              formRetention: 'سنتين',
            ),
            const SizedBox(height: 18),
            AuditReportMetadataGrid(
              report: loaded.report,
              auditDateCtrl: _ctrls.auditDate,
              auditNumberCtrl: _ctrls.auditNumber,
              processNameCtrl: _ctrls.processName,
              departmentNameCtrl: _ctrls.departmentName,
              auditTeamCtrls: _ctrls.auditTeam,
              onAddAuditTeamMember: () {
                setState(() => _ctrls.auditTeam.add(TextEditingController()));
                _push(loaded.report);
              },
              onRemoveAuditTeamMember: (i) {
                setState(() => _ctrls.auditTeam.removeAt(i).dispose());
                _push(loaded.report);
              },
              openingAttendeeCtrls: _ctrls.openingAttendees,
              onAddOpeningAttendee: () {
                setState(
                  () => _ctrls.openingAttendees.add(TextEditingController()),
                );
                _push(loaded.report);
              },
              onRemoveOpeningAttendee: (i) {
                setState(() => _ctrls.openingAttendees.removeAt(i).dispose());
                _push(loaded.report);
              },
              processOwnerCtrl: _ctrls.processOwner,
              processOwnerTitleCtrl: _ctrls.processOwnerTitle,
              closingAttendeeCtrls: _ctrls.closingAttendees,
              onAddClosingAttendee: () {
                setState(
                  () => _ctrls.closingAttendees.add(TextEditingController()),
                );
                _push(loaded.report);
              },
              onRemoveClosingAttendee: (i) {
                setState(() => _ctrls.closingAttendees.removeAt(i).dispose());
                _push(loaded.report);
              },
              onChanged: () => _push(loaded.report),
              isManager: widget.user.isManager,
              notes: _notes,
              onSaveNote: (k, l, n) => _saveFieldNote(loaded, k, l, n),
            ),
            const SizedBox(height: 18),
            ReportTextArea(
              label: 'ملخص المراجعة',
              hint: 'اكتب ملخصاً شاملاً لنتائج المراجعة الداخلية...',
              controller: _ctrls.summary,
              minLines: 4,
              onChanged: () => _push(loaded.report),
              noteWidget: FieldNoteButton(
                isManager: widget.user.isManager,
                existingNote: _notes['summary'],
                fieldLabel: 'ملخص المراجعة',
                onSaveNote: (n) =>
                    _saveFieldNote(loaded, 'summary', 'ملخص المراجعة', n),
              ),
            ),
            const SizedBox(height: 16),
            ReportTextArea(
              label: 'نقاط القوة',
              hint: 'أدخل نقاط القوة المرصودة...',
              controller: _ctrls.strengths,
              minLines: 3,
              onChanged: () => _push(loaded.report),
              noteWidget: FieldNoteButton(
                isManager: widget.user.isManager,
                existingNote: _notes['strengths'],
                fieldLabel: 'نقاط القوة',
                onSaveNote: (n) =>
                    _saveFieldNote(loaded, 'strengths', 'نقاط القوة', n),
              ),
            ),
            const SizedBox(height: 16),
            ReportTextArea(
              label: 'فرص التحسين / الملاحظات العامة',
              hint: 'أدخل فرص التحسين الممكنة والملاحظات العامة...',
              controller: _ctrls.improvement,
              minLines: 3,
              onChanged: () => _push(loaded.report),
              noteWidget: FieldNoteButton(
                isManager: widget.user.isManager,
                existingNote: _notes['improvement'],
                fieldLabel: 'فرص التحسين / الملاحظات العامة',
                onSaveNote: (n) => _saveFieldNote(
                  loaded,
                  'improvement',
                  'فرص التحسين / الملاحظات العامة',
                  n,
                ),
              ),
            ),
            const SizedBox(height: 20),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 16),
            AuditReportActionsBar(
              isSaving: loaded.isSaving || _isSubmitting,
              isCompleted:
                  loaded.audit.status == 'تمت الموافقة' || loaded.isCompleted,
              isManager: widget.user.isManager,
              onSave: () => _saveAndGet(),
              onPreview: () {
                if (!_validateForm()) return;
                final currentReport = _ctrls.applyTo(loaded.report);
                PdfActionsHelper.preview(
                  context,
                  title:
                      'معاينة تقرير مراجعة الجودة (${currentReport.formCode})',
                  fileName: fileName,
                  buildBytes: () => ArabicPdfService.generateAuditReportPdf(
                    audit: loaded.audit,
                    report: currentReport,
                  ),
                );
              },
              onExportPdf: () {
                if (!_validateForm()) return;
                final currentReport = _ctrls.applyTo(loaded.report);
                PdfActionsHelper.exportWithDialog(
                  context,
                  suggestedName: fileName,
                  buildBytes: () => ArabicPdfService.generateAuditReportPdf(
                    audit: loaded.audit,
                    report: currentReport,
                  ),
                );
              },
              onPrint: () {
                if (!_validateForm()) return;
                final currentReport = _ctrls.applyTo(loaded.report);
                PdfActionsHelper.printDirect(
                  name: fileName,
                  buildBytes: () => ArabicPdfService.generateAuditReportPdf(
                    audit: loaded.audit,
                    report: currentReport,
                  ),
                );
              },
              onCompleteAudit: () => _submitForReview(loaded),
              onRequestRevision: widget.user.isManager
                  ? () => _requestRevision(loaded)
                  : null,
              onApproveAudit: widget.user.isManager
                  ? () => _approveAudit(loaded)
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
