import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/Audit_Report/domain/usecases/load_or_init_audit_report_usecase.dart';
import '../../features/Audit_Report/domain/usecases/save_audit_report_usecase.dart';
import '../../features/Corrective_Action/domain/usecases/create_corrective_action_usecase.dart';
import '../../features/Corrective_Action/domain/usecases/save_corrective_action_usecase.dart';
import '../../features/List_of_questions/domain/usecases/create_or_load_audit_usecase.dart';
import '../../features/List_of_questions/domain/usecases/save_questions_usecase.dart';
import '../../features/List_of_questions/presentation/cubit/questions_cubit.dart';
import '../../features/List_of_questions/presentation/pages/list_of_questions_page.dart';
import '../../features/Signin/domain/entities/user_entity.dart';
import '../sync/server_sync_service.dart';
import '../widgets/app_sidebar.dart';

class AuditNavigationHelper {
  AuditNavigationHelper._();

  static Future<void> pushChecklist(
    BuildContext context, {
    required UserEntity user,
    required VoidCallback onLogout,
    required ValueChanged<SidebarSection> onNavigateSection,
    required LoadOrInitAuditReportUseCase loadOrInitAuditReportUseCase,
    required SaveAuditReportUseCase saveAuditReportUseCase,
    required CreateCorrectiveActionUseCase createCorrectiveActionUseCase,
    required SaveCorrectiveActionUseCase saveCorrectiveActionUseCase,
    required QuestionsCubit Function() createCubit,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => createCubit(),
          child: ListOfQuestionsPage(
            user: user,
            onLogout: onLogout,
            onNavigateSection: onNavigateSection,
            loadOrInitAuditReportUseCase: loadOrInitAuditReportUseCase,
            saveAuditReportUseCase: saveAuditReportUseCase,
            createCorrectiveActionUseCase: createCorrectiveActionUseCase,
            saveCorrectiveActionUseCase: saveCorrectiveActionUseCase,
          ),
        ),
      ),
    );
  }

  static Future<bool> openAuditByNumber(
    BuildContext context, {
    required String auditNumber,
    required ServerSyncService syncService,
    required CreateOrLoadAuditUseCase createOrLoadAuditUseCase,
    required SaveQuestionsUseCase saveQuestionsUseCase,
    required UserEntity user,
    required VoidCallback onLogout,
    required ValueChanged<SidebarSection> onNavigateSection,
    required LoadOrInitAuditReportUseCase loadOrInitAuditReportUseCase,
    required SaveAuditReportUseCase saveAuditReportUseCase,
    required CreateCorrectiveActionUseCase createCorrectiveActionUseCase,
    required SaveCorrectiveActionUseCase saveCorrectiveActionUseCase,
  }) async {
    final localId = await syncService.ensureAuditInLocalDbByNumber(auditNumber);
    if (localId == null || !context.mounted) return false;
    await pushChecklist(
      context,
      user: user,
      onLogout: onLogout,
      onNavigateSection: onNavigateSection,
      loadOrInitAuditReportUseCase: loadOrInitAuditReportUseCase,
      saveAuditReportUseCase: saveAuditReportUseCase,
      createCorrectiveActionUseCase: createCorrectiveActionUseCase,
      saveCorrectiveActionUseCase: saveCorrectiveActionUseCase,
      createCubit: () => QuestionsCubit(
        createOrLoadAuditUseCase: createOrLoadAuditUseCase,
        saveQuestionsUseCase: saveQuestionsUseCase,
      )..loadExistingAudit(localId),
    );
    return true;
  }
}
