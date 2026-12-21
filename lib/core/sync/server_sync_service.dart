import '../../features/Corrective_Action/data/models/corrective_action_model.dart';
import '../../features/List_of_questions/data/models/audit_model.dart';
import '../database/app_database.dart';
import 'server_audit_sync.dart';
import 'server_config_sync.dart';
import 'server_sync_models.dart';

class ServerSyncService {
  final ServerConfigSync _configSync;
  final ServerAuditSync _auditSync;

  ServerSyncService(AppDatabase database)
    : _configSync = ServerConfigSync(database),
      _auditSync = ServerAuditSync(database, ServerConfigSync(database));

  Future<String> getServerPath() => _configSync.getServerPath();
  Future<void> setServerPath(String path) => _configSync.setServerPath(path);
  Future<String> getCurrentCycle() => _configSync.getCurrentCycle();
  Future<void> setCurrentCycle(String cycle) =>
      _configSync.setCurrentCycle(cycle);
  Future<bool> testConnection([String? customPath]) =>
      _configSync.testConnection(customPath);
  Future<void> pushConfigToServer() => _configSync.pushConfigToServer();
  Future<void> pullConfigFromServer() => _configSync.pullConfigFromServer();

  Future<void> pushAuditToServer(int auditId) =>
      _auditSync.pushAuditToServer(auditId);
  Future<void> syncPendingAudits() => _auditSync.syncPendingAudits();
  Future<Map<int, LockedProcessInfo>> getLockedProcessesForCurrentCycle({
    String? targetYear,
  }) => _auditSync.getLockedProcessesForCurrentCycle(targetYear: targetYear);
  Future<List<ServerAuditSummary>> loadAllAuditsForManager() =>
      _auditSync.loadAllAuditsForManager();
  Future<void> pushCorrectiveActionToServer(CorrectiveActionModel car) =>
      _auditSync.pushCorrectiveActionToServer(car);
  Future<String?> fetchNextCorrectiveActionNumber() =>
      _auditSync.fetchNextCorrectiveActionNumber();
  Future<List<CorrectiveActionModel>> loadAllCorrectiveActionsFromServer({
    String? requesterUsername,
  }) => _auditSync.loadAllCorrectiveActionsFromServer(
    requesterUsername: requesterUsername,
  );
  Future<List<AuditModel>> loadAllSavedAuditsMerged() =>
      _auditSync.loadAllSavedAuditsMerged();
  Future<int?> ensureAuditInLocalDb(AuditModel audit) =>
      _auditSync.ensureAuditInLocalDb(audit);
  Future<int?> ensureAuditInLocalDbByNumber(String auditNumber) =>
      _auditSync.ensureAuditInLocalDbByNumber(auditNumber);
  Future<List<NonConformityItemSummary>> loadAllNonConformityItems() =>
      _auditSync.loadAllNonConformityItems();
}
