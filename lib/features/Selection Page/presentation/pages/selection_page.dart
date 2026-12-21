import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/sync/review_workflow_service.dart';
import '../../../../core/sync/server_sync_service.dart';
import '../../../../core/utils/app_theme.dart';
import '../../../../core/utils/audit_navigation_helper.dart';
import '../../../../core/widgets/app_sidebar.dart';
import '../../../../core/widgets/app_top_bar.dart';
import '../../../../core/widgets/notifications_view.dart';
import '../../../../core/widgets/server_settings_dialog.dart';
import '../../../Audit_Report/domain/usecases/load_or_init_audit_report_usecase.dart';
import '../../../Audit_Report/domain/usecases/save_audit_report_usecase.dart';
import '../../../Corrective_Action/domain/usecases/create_corrective_action_usecase.dart';
import '../../../Corrective_Action/domain/usecases/get_all_corrective_actions_usecase.dart';
import '../../../Corrective_Action/domain/usecases/save_corrective_action_usecase.dart';
import '../../../Corrective_Action/presentation/cubit/corrective_actions_log_cubit.dart';
import '../../../Corrective_Action/presentation/widgets/corrective_actions_log_view.dart';
import '../../../List_of_questions/domain/entities/audit_entity.dart';
import '../../../List_of_questions/domain/usecases/create_or_load_audit_usecase.dart';
import '../../../List_of_questions/domain/usecases/get_user_audits_usecase.dart';
import '../../../List_of_questions/domain/usecases/save_questions_usecase.dart';
import '../../../List_of_questions/presentation/cubit/questions_cubit.dart';
import '../../../Signin/domain/entities/user_entity.dart';
import '../cubit/selection_cubit.dart';
import '../cubit/selection_state.dart';
import '../widgets/auditor_home_view.dart';
import '../widgets/saved_audits_view.dart';
import '../widgets/selection_body.dart';

class SelectionPage extends StatefulWidget {
  final UserEntity user;
  final VoidCallback onLogout;
  final ServerSyncService syncService;
  final CreateOrLoadAuditUseCase createOrLoadAuditUseCase;
  final SaveQuestionsUseCase saveQuestionsUseCase;
  final GetUserAuditsUseCase getUserAuditsUseCase;
  final LoadOrInitAuditReportUseCase loadOrInitAuditReportUseCase;
  final SaveAuditReportUseCase saveAuditReportUseCase;
  final GetAllCorrectiveActionsUseCase getAllCorrectiveActionsUseCase;
  final CreateCorrectiveActionUseCase createCorrectiveActionUseCase;
  final SaveCorrectiveActionUseCase saveCorrectiveActionUseCase;

  const SelectionPage({
    super.key,
    required this.user,
    required this.onLogout,
    required this.syncService,
    required this.createOrLoadAuditUseCase,
    required this.saveQuestionsUseCase,
    required this.getUserAuditsUseCase,
    required this.loadOrInitAuditReportUseCase,
    required this.saveAuditReportUseCase,
    required this.getAllCorrectiveActionsUseCase,
    required this.createCorrectiveActionUseCase,
    required this.saveCorrectiveActionUseCase,
  });

  @override
  State<SelectionPage> createState() => _SelectionPageState();
}

class _SelectionPageState extends State<SelectionPage> {
  SidebarSection _activeSection = SidebarSection.home;
  List<AuditEntity> _savedAudits = const [];
  bool _loadingAudits = false;
  int _unreadNotifications = 0;

  @override
  void initState() {
    super.initState();
    _loadSavedAudits();
    _loadUnreadCount();
  }

  Future<void> _loadUnreadCount() async {
    try {
      final count = await ReviewWorkflowService.instance.getUnreadCount(
        username: widget.user.username,
        isManager: widget.user.isManager,
      );
      if (mounted) setState(() => _unreadNotifications = count);
    } catch (_) {}
  }

  Future<void> _loadSavedAudits() async {
    setState(() => _loadingAudits = true);
    try {
      final audits = await widget.getUserAuditsUseCase(widget.user.id);
      if (mounted) {
        setState(() {
          _savedAudits = audits;
          _loadingAudits = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingAudits = false);
    }
  }

  Future<void> _pushChecklist(QuestionsCubit Function() createCubit) async {
    await AuditNavigationHelper.pushChecklist(
      context,
      user: widget.user,
      onLogout: widget.onLogout,
      onNavigateSection: _handleSidebarNavigation,
      loadOrInitAuditReportUseCase: widget.loadOrInitAuditReportUseCase,
      saveAuditReportUseCase: widget.saveAuditReportUseCase,
      createCorrectiveActionUseCase: widget.createCorrectiveActionUseCase,
      saveCorrectiveActionUseCase: widget.saveCorrectiveActionUseCase,
      createCubit: createCubit,
    );
    if (mounted) {
      _loadSavedAudits();
      _loadUnreadCount();
      context.read<SelectionCubit>().refreshLocks();
    }
  }

  void _handleSidebarNavigation(SidebarSection section) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => _activeSection = section);
    if (section == SidebarSection.myAudits || section == SidebarSection.home) {
      _loadSavedAudits();
    } else if (section == SidebarSection.newAudit) {
      context.read<SelectionCubit>().refreshLocks();
    }
  }

  void _openNewChecklist(SelectionLoaded state) {
    final dept = state.selectedDepartment;
    final proc = state.selectedProcess;
    if (dept == null || proc == null) return;

    _pushChecklist(
      () =>
          QuestionsCubit(
            createOrLoadAuditUseCase: widget.createOrLoadAuditUseCase,
            saveQuestionsUseCase: widget.saveQuestionsUseCase,
          )..startNewAudit(
            auditorId: widget.user.id,
            auditorName: widget.user.fullName,
            auditorUsername: widget.user.username,
            departmentId: dept.id,
            departmentName: dept.name,
            processId: proc.id,
            processName: proc.name,
            processCode: proc.code,
            plannedDate: state.plannedDate,
          ),
    );
  }

  Future<void> _openExistingAudit(AuditEntity audit) async {
    final localId =
        audit.id ??
        await widget.syncService.ensureAuditInLocalDbByNumber(
          audit.auditNumber,
        );
    if (localId == null || !mounted) return;
    _pushChecklist(
      () => QuestionsCubit(
        createOrLoadAuditUseCase: widget.createOrLoadAuditUseCase,
        saveQuestionsUseCase: widget.saveQuestionsUseCase,
      )..loadExistingAudit(localId),
    );
  }

  Future<void> _openAuditByNumber(String auditNumber) async {
    final localId = await widget.syncService.ensureAuditInLocalDbByNumber(
      auditNumber,
    );
    if (localId == null || !mounted) return;
    await _pushChecklist(
      () => QuestionsCubit(
        createOrLoadAuditUseCase: widget.createOrLoadAuditUseCase,
        saveQuestionsUseCase: widget.saveQuestionsUseCase,
      )..loadExistingAudit(localId),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      drawer: Drawer(
        child: AppSidebar(
          userFullName: widget.user.fullName,
          userTitle: widget.user.title,
          activeSection: _activeSection,
          unreadNotificationsCount: _unreadNotifications,
          onSelectSection: (section) {
            Navigator.of(context).pop();
            setState(() => _activeSection = section);
            if (section == SidebarSection.myAudits) _loadSavedAudits();
            _loadUnreadCount();
          },
          onOpenServerSettings: () {
            Navigator.of(context).pop();
            ServerSettingsDialog.show(
              context,
              syncService: widget.syncService,
            );
          },
          onLogout: widget.onLogout,
        ),
      ),
      body: Column(
        children: [
          AppTopBar(user: widget.user),
          Expanded(child: _buildActiveSection()),
        ],
      ),
    );
  }

  Widget _buildActiveSection() {
    if (_activeSection == SidebarSection.home) {
      return AuditorHomeView(
        user: widget.user,
        isLoading: _loadingAudits,
        audits: _savedAudits,
        onStartNewAudit: () {
          setState(() => _activeSection = SidebarSection.newAudit);
          context.read<SelectionCubit>().refreshLocks();
        },
        onViewAllAudits: () =>
            setState(() => _activeSection = SidebarSection.myAudits),
        onOpenAudit: _openExistingAudit,
      );
    }
    if (_activeSection == SidebarSection.myAudits) {
      return SavedAuditsView(
        isLoading: _loadingAudits,
        audits: _savedAudits,
        onStartNew: () =>
            setState(() => _activeSection = SidebarSection.newAudit),
        onOpenAudit: _openExistingAudit,
      );
    }
    if (_activeSection == SidebarSection.notifications) {
      return NotificationsView(
        username: widget.user.username,
        isManager: widget.user.isManager,
        onOpenAuditNumber: _openAuditByNumber,
        onNotificationsChanged: _loadUnreadCount,
      );
    }
    if (_activeSection == SidebarSection.correctiveActionsLog) {
      return BlocProvider(
        create: (_) =>
            CorrectiveActionsLogCubit(
              getAllUseCase: widget.getAllCorrectiveActionsUseCase,
            )..loadRequests(
              requesterUsername: widget.user.username,
              isManager: widget.user.isManager,
            ),
        child: CorrectiveActionsLogView(
          user: widget.user,
          onLogout: widget.onLogout,
          onBackHome: () =>
              setState(() => _activeSection = SidebarSection.newAudit),
          onNavigateSection: _handleSidebarNavigation,
          createCorrectiveActionUseCase: widget.createCorrectiveActionUseCase,
          saveCorrectiveActionUseCase: widget.saveCorrectiveActionUseCase,
        ),
      );
    }
    return SelectionBody(onStartAudit: _openNewChecklist);
  }
}
