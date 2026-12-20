import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/sync/review_workflow_models.dart';
import '../../../../core/sync/review_workflow_service.dart';
import '../../../../core/utils/app_feedback.dart';
import '../../../../core/utils/app_theme.dart';
import '../../../../core/utils/arabic_pdf_service.dart';
import '../../../../core/utils/pdf_actions_helper.dart';
import '../../../../core/utils/responsive_helper.dart';
import '../../../../core/widgets/app_sidebar.dart';
import '../../../../core/widgets/form_header_card.dart';
import '../../../Audit_Report/domain/usecases/load_or_init_audit_report_usecase.dart';
import '../../../Audit_Report/domain/usecases/save_audit_report_usecase.dart';
import '../../../Audit_Report/presentation/cubit/audit_report_cubit.dart';
import '../../../Audit_Report/presentation/pages/audit_report_page.dart';
import '../../../Corrective_Action/domain/usecases/create_corrective_action_usecase.dart';
import '../../../Corrective_Action/domain/usecases/save_corrective_action_usecase.dart';
import '../../../Signin/domain/entities/user_entity.dart';
import '../cubit/questions_cubit.dart';
import '../cubit/questions_state.dart';
import '../widgets/questions_metadata_card.dart';
import '../widgets/questions_table_card.dart';
import '../widgets/questions_top_bar.dart';

class ListOfQuestionsPage extends StatefulWidget {
  final UserEntity user;
  final VoidCallback onLogout;
  final ValueChanged<SidebarSection> onNavigateSection;
  final LoadOrInitAuditReportUseCase loadOrInitAuditReportUseCase;
  final SaveAuditReportUseCase saveAuditReportUseCase;
  final CreateCorrectiveActionUseCase createCorrectiveActionUseCase;
  final SaveCorrectiveActionUseCase saveCorrectiveActionUseCase;

  const ListOfQuestionsPage({
    super.key,
    required this.user,
    required this.onLogout,
    required this.onNavigateSection,
    required this.loadOrInitAuditReportUseCase,
    required this.saveAuditReportUseCase,
    required this.createCorrectiveActionUseCase,
    required this.saveCorrectiveActionUseCase,
  });

  @override
  State<ListOfQuestionsPage> createState() => _ListOfQuestionsPageState();
}

class _ListOfQuestionsPageState extends State<ListOfQuestionsPage> {
  final _formKey = GlobalKey<FormState>();
  bool _isNavigating = false;
  Map<String, ReviewNote> _notes = const {};
  int? _notesAuditId;

  Future<void> _loadNotesIfNeeded(int? auditId) async {
    if (auditId == null || _notesAuditId == auditId) return;
    _notesAuditId = auditId;
    final loaded = await ReviewWorkflowService.instance.loadNotes(
      auditId,
      'checklist',
    );
    if (mounted) {
      setState(() => _notes = loaded);
    }
  }

  Future<void> _saveFieldNote(
    QuestionsLoaded loaded,
    String fieldKey,
    String fieldLabel,
    String note,
  ) async {
    final latest = loaded.audit.id == null
        ? await _saveAndGetLatest(context)
        : loaded;
    if (latest == null || latest.audit.id == null) return;
    await ReviewWorkflowService.instance.saveFieldNote(
      auditId: latest.audit.id!,
      auditNumber: latest.audit.auditNumber,
      pageType: 'checklist',
      fieldKey: fieldKey,
      fieldLabel: fieldLabel,
      note: note,
      authorName: widget.user.fullName,
    );
    final updated = await ReviewWorkflowService.instance.loadNotes(
      latest.audit.id!,
      'checklist',
    );
    if (mounted) setState(() => _notes = updated);
  }

  Future<void> _requestRevision(QuestionsLoaded loaded) async {
    final latest = await _saveAndGetLatest(context);
    if (latest == null || latest.audit.id == null || !mounted) return;
    await ReviewWorkflowService.instance.updateAuditStatusAndSync(
      auditId: latest.audit.id!,
      status: 'تحتاج إعادة نظر',
    );
    final recipient = latest.audit.auditorUsername.isNotEmpty
        ? latest.audit.auditorUsername
        : latest.audit.auditorName;
    await ReviewWorkflowService.instance.sendNotification(
      recipientUsername: recipient,
      senderName: widget.user.fullName,
      title: 'مطلوب إعادة النظر في المراجعة',
      message:
          'أضاف المدير ${widget.user.fullName} ملاحظات على المراجعة رقم ${latest.audit.auditNumber} (${latest.audit.processName}). يرجى المراجعة والتعديل.',
      auditNumber: latest.audit.auditNumber,
      type: 'revision_requested',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('تم إرسال ملاحظات إعادة النظر للمراجع بنجاح'),
        backgroundColor: AppColors.successGreen,
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.of(context).pop();
  }

  Future<void> _resubmitToManager(QuestionsLoaded loaded) async {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);
    try {
      final latest = await _saveAndGetLatest(context);
      if (latest == null || latest.audit.id == null || !mounted) return;
      await ReviewWorkflowService.instance.submitAuditForManager(
        auditId: latest.audit.id!,
        auditNumber: latest.audit.auditNumber,
        processName: latest.audit.processName,
        senderName: widget.user.fullName,
        wasRevision: true,
      );
      if (!mounted) return;
      AppFeedback.showSuccess(
        context,
        'تم حفظ التعديلات وإرسال المراجعة للمدير',
      );
      widget.onNavigateSection(SidebarSection.home);
    } finally {
      if (mounted) setState(() => _isNavigating = false);
    }
  }

  void _showError(String message) => AppFeedback.showError(context, message);

  bool _validateForm(QuestionsLoaded loaded) {
    final validFields = _formKey.currentState?.validate() ?? false;
    if (!validFields) {
      _showError('يرجى استكمال جميع الحقول المطلوبة في البيانات الأساسية');
      return false;
    }
    final hasQuestion =
        loaded.items.isNotEmpty &&
        loaded.items.any((item) => item.requirement.trim().isNotEmpty);
    if (!hasQuestion) {
      _showError('يجب إضافة سؤال واحد على الأقل في قائمة الأسئلة');
      return false;
    }
    return true;
  }

  Future<QuestionsLoaded?> _saveAndGetLatest(BuildContext context) async {
    final cubit = context.read<QuestionsCubit>();
    final current = cubit.state;
    if (current is! QuestionsLoaded) return null;
    if (!_validateForm(current)) return null;

    final saved = await cubit.save();
    if (!saved || !mounted) return null;
    final state = cubit.state;
    return state is QuestionsLoaded ? state : null;
  }

  Future<void> _goToAuditReport(BuildContext context) async {
    if (_isNavigating) return;
    setState(() => _isNavigating = true);
    try {
      final latest = await _saveAndGetLatest(context);
      if (latest == null || !mounted) return;

      final nonConformities = latest.items
          .where((item) => item.isCompliant == false)
          .length;

      // Pre-load report before pushing the route to avoid transition lag.
      final preloadedReport = await widget.loadOrInitAuditReportUseCase(
        audit: latest.audit,
        nonConformitiesCount: nonConformities,
      );
      if (!mounted) return;

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => BlocProvider(
            create: (_) => AuditReportCubit(
              loadOrInitUseCase: widget.loadOrInitAuditReportUseCase,
              saveReportUseCase: widget.saveAuditReportUseCase,
            )..setPreloaded(audit: latest.audit, report: preloadedReport),
            child: AuditReportPage(
              user: widget.user,
              onLogout: widget.onLogout,
              onNavigateSection: widget.onNavigateSection,
              createCorrectiveActionUseCase:
                  widget.createCorrectiveActionUseCase,
              saveCorrectiveActionUseCase: widget.saveCorrectiveActionUseCase,
            ),
          ),
        ),
      );

      // Refresh audit state after returning from AuditReportPage.
      if (mounted && latest.audit.id != null) {
        await context.read<QuestionsCubit>().loadExistingAudit(
          latest.audit.id!,
        );
      }
    } finally {
      if (mounted) setState(() => _isNavigating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = ResponsiveHelper.isDesktop(context);
    final sidebar = AppSidebar(
      userFullName: widget.user.fullName,
      userTitle: widget.user.title,
      activeSection: SidebarSection.newAudit,
      isManager: widget.user.isManager,
      onSelectSection: widget.onNavigateSection,
      onLogout: widget.onLogout,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: isDesktop ? null : Drawer(child: sidebar),
      body: Row(
        children: [
          if (isDesktop) sidebar,
          Expanded(
            child: BlocConsumer<QuestionsCubit, QuestionsState>(
              listener: (context, state) {
                if (state is QuestionsLoaded && state.feedbackMessage != null) {
                  if (state.isFeedbackError) {
                    AppFeedback.showError(context, state.feedbackMessage!);
                  } else {
                    AppFeedback.showSuccess(context, state.feedbackMessage!);
                  }
                }
              },
              builder: (context, state) {
                if (state is QuestionsLoading || state is QuestionsInitial) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state is QuestionsError) {
                  return Center(child: Text(state.message));
                }

                final loaded = state as QuestionsLoaded;
                _loadNotesIfNeeded(loaded.audit.id);
                final fileName = '${loaded.audit.auditNumber}_QSE04_F06.pdf';
                final isRevision = loaded.audit.status == 'تحتاج إعادة نظر';

                return Column(
                  children: [
                    QuestionsTopBar(
                      isDesktop: isDesktop,
                      isSaving: loaded.isSaving || _isNavigating,
                      formCode: loaded.audit.formCode,
                      onBack: () => Navigator.of(context).pop(),
                      onSave: () => _saveAndGetLatest(context),
                      onRequestRevision: widget.user.isManager
                          ? () => _requestRevision(loaded)
                          : null,
                      onResubmitToManager:
                          (!widget.user.isManager && isRevision)
                          ? () => _resubmitToManager(loaded)
                          : null,
                      onPreview: () {
                        if (!_validateForm(loaded)) return;
                        PdfActionsHelper.preview(
                          context,
                          title:
                              'معاينة وطباعة قائمة الأسئلة (${loaded.audit.formCode})',
                          fileName: fileName,
                          buildBytes: () =>
                              ArabicPdfService.generateChecklistPdf(
                                audit: loaded.audit,
                                items: loaded.items,
                              ),
                        );
                      },
                      onExportPdf: () {
                        if (!_validateForm(loaded)) return;
                        PdfActionsHelper.exportWithDialog(
                          context,
                          suggestedName: fileName,
                          buildBytes: () =>
                              ArabicPdfService.generateChecklistPdf(
                                audit: loaded.audit,
                                items: loaded.items,
                              ),
                        );
                      },
                      onPrint: () {
                        if (!_validateForm(loaded)) return;
                        PdfActionsHelper.printDirect(
                          name: fileName,
                          buildBytes: () =>
                              ArabicPdfService.generateChecklistPdf(
                                audit: loaded.audit,
                                items: loaded.items,
                              ),
                        );
                      },
                      onNextReport: (loaded.isSaving || _isNavigating)
                          ? null
                          : () => _goToAuditReport(context),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(22),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1120),
                            child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  FormHeaderCard(
                                    title: 'قائمة الأسئلة للمراجعة الداخلية',
                                    formCode: 'QSE:04 / F: 06',
                                    formDate: '18/8/2018',
                                    formRetention: 'واحدة',
                                  ),
                                  const SizedBox(height: 16),
                                  QuestionsMetadataCard(
                                    audit: loaded.audit,
                                    isManager: widget.user.isManager,
                                    notes: _notes,
                                    onSaveNote: (k, l, n) =>
                                        _saveFieldNote(loaded, k, l, n),
                                    onChanged: (u) => context
                                        .read<QuestionsCubit>()
                                        .updateAuditMetadata(u),
                                  ),
                                  const SizedBox(height: 16),
                                  QuestionsTableCard(
                                    items: loaded.items,
                                    isManager: widget.user.isManager,
                                    notes: _notes,
                                    onSaveNote: (k, l, n) =>
                                        _saveFieldNote(loaded, k, l, n),
                                    onAddItem: () => context
                                        .read<QuestionsCubit>()
                                        .addItem(),
                                    onUpdateItem: (i, u) => context
                                        .read<QuestionsCubit>()
                                        .updateItem(i, u),
                                    onRemoveItem: (i) => context
                                        .read<QuestionsCubit>()
                                        .removeItem(i),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
