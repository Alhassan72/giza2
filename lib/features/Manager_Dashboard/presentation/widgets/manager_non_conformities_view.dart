import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/di/app_dependencies.dart';
import '../../../../core/sync/server_sync_models.dart';
import '../../../../core/utils/app_theme.dart';
import '../../../../core/utils/evidence_helper.dart';
import '../../../../core/widgets/app_sidebar.dart';
import '../../../Corrective_Action/presentation/cubit/corrective_action_form_cubit.dart';
import '../../../Corrective_Action/presentation/pages/corrective_action_page.dart';
import '../../../Signin/domain/entities/user_entity.dart';
import 'non_conformity_department_card.dart';
import 'non_conformity_details_dialog.dart';

enum NonConformitySearchField {
  all('الكل'),
  itemNumber('رقم البند'),
  department('الإدارة / القسم'),
  process('العملية'),
  requirement('المتطلب'),
  auditNumber('رقم المراجعة'),
  auditor('المراجع');

  final String label;
  const NonConformitySearchField(this.label);
}

class ManagerNonConformitiesView extends StatefulWidget {
  final UserEntity user;
  final AppDependencies deps;
  final VoidCallback onLogout;
  final ValueChanged<SidebarSection> onNavigateSection;

  const ManagerNonConformitiesView({
    super.key,
    required this.user,
    required this.deps,
    required this.onLogout,
    required this.onNavigateSection,
  });

  @override
  State<ManagerNonConformitiesView> createState() =>
      _ManagerNonConformitiesViewState();
}

class _ManagerNonConformitiesViewState
    extends State<ManagerNonConformitiesView> {
  List<NonConformityItemSummary> _items = const [];
  bool _loading = true;
  String _searchQuery = '';
  NonConformitySearchField _searchField = NonConformitySearchField.all;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await widget.deps.syncService.loadAllNonConformityItems();
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openCorrectiveAction(NonConformityItemSummary item) async {
    final localAuditId = item.auditId ??
        await widget.deps.syncService
            .ensureAuditInLocalDbByNumber(item.auditNumber);
    if (!mounted) return;

    final evidence = EvidenceHelper.displayText(item.physicalEvidence).trim();
    final desc = StringBuffer()
      ..writeln('الإدارة: ${item.departmentName} — العملية: ${item.processName}')
      ..writeln('رقم البند (${item.itemNumber}): ${item.requirement}');
    if (evidence.isNotEmpty) desc.write('الدليل المادي: $evidence');

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider(
          create: (_) => CorrectiveActionFormCubit(
            createUseCase: widget.deps.createCorrectiveActionUseCase,
            saveUseCase: widget.deps.saveCorrectiveActionUseCase,
          )..initNew(
              auditId: localAuditId,
              auditNumber: item.auditNumber,
              requesterName: widget.user.fullName,
              requesterUsername: widget.user.username,
              initialDescription: desc.toString().trim(),
            ),
          child: CorrectiveActionPage(
            user: widget.user,
            onLogout: widget.onLogout,
            onNavigateSection: widget.onNavigateSection,
          ),
        ),
      ),
    );
  }

  bool _matchesSearch(NonConformityItemSummary item, String q) {
    switch (_searchField) {
      case NonConformitySearchField.itemNumber:
        return '${item.itemNumber}'.contains(q);
      case NonConformitySearchField.department:
        return item.departmentName.toLowerCase().contains(q);
      case NonConformitySearchField.process:
        return item.processName.toLowerCase().contains(q);
      case NonConformitySearchField.requirement:
        return item.requirement.toLowerCase().contains(q);
      case NonConformitySearchField.auditNumber:
        return item.auditNumber.toLowerCase().contains(q);
      case NonConformitySearchField.auditor:
        return item.auditorName.toLowerCase().contains(q);
      case NonConformitySearchField.all:
        return '${item.itemNumber}'.contains(q) ||
            item.departmentName.toLowerCase().contains(q) ||
            item.processName.toLowerCase().contains(q) ||
            item.requirement.toLowerCase().contains(q) ||
            item.auditNumber.toLowerCase().contains(q) ||
            item.auditorName.toLowerCase().contains(q) ||
            EvidenceHelper.displayText(item.physicalEvidence)
                .toLowerCase()
                .contains(q);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchQuery.trim().toLowerCase();
    final filtered =
        q.isEmpty ? _items : _items.where((i) => _matchesSearch(i, q)).toList();

    final grouped = <String, Map<String, List<NonConformityItemSummary>>>{};
    for (final item in filtered) {
      grouped
          .putIfAbsent(item.departmentName, () => {})
          .putIfAbsent(item.processName, () => [])
          .add(item);
    }

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'طلب إجراء تصحيحي — بنود عدم التوافق',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  OutlinedButton.icon(
                    onPressed: _load,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('تحديث'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildSearchBar(),
              const SizedBox(height: 16),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : grouped.isEmpty
                        ? _emptyState()
                        : ListView(
                            children: [
                              for (final entry in grouped.entries)
                                NonConformityDepartmentCard(
                                  departmentName: entry.key,
                                  processes: entry.value,
                                  onShowDetails: (item) =>
                                      NonConformityDetailsDialog.show(
                                    context,
                                    item: item,
                                    onCreateCorrectiveAction: () =>
                                        _openCorrectiveAction(item),
                                  ),
                                  onCreateCar: _openCorrectiveAction,
                                ),
                            ],
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar() {
    return Row(
      children: [
        SizedBox(
          width: 190,
          child: DropdownButtonFormField<NonConformitySearchField>(
            initialValue: _searchField,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: 'البحث بواسطة',
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
            items: NonConformitySearchField.values
                .map((f) => DropdownMenuItem(value: f, child: Text(f.label)))
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _searchField = val);
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: _searchField == NonConformitySearchField.all
                  ? 'ابحث في جميع الحقول...'
                  : 'أدخل ${_searchField.label} للبحث...',
              prefixIcon: const Icon(Icons.search, size: 20),
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: AppColors.border),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: const Center(
        child: Text(
          'لا توجد بنود عدم توافق مسجلة حالياً.',
          style: TextStyle(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
