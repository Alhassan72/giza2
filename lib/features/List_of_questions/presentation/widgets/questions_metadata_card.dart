import 'package:flutter/material.dart';
import '../../../../core/sync/review_workflow_models.dart';
import '../../../../core/utils/app_theme.dart';
import '../../../../core/widgets/date_picker_field.dart';
import '../../../../core/widgets/field_note_button.dart';
import '../../domain/entities/audit_entity.dart';

class QuestionsMetadataCard extends StatefulWidget {
  final AuditEntity audit;
  final ValueChanged<AuditEntity> onChanged;
  final bool isManager;
  final Map<String, ReviewNote> notes;
  final void Function(String fieldKey, String fieldLabel, String note)?
      onSaveNote;

  const QuestionsMetadataCard({
    super.key,
    required this.audit,
    required this.onChanged,
    this.isManager = false,
    this.notes = const {},
    this.onSaveNote,
  });

  @override
  State<QuestionsMetadataCard> createState() => _QuestionsMetadataCardState();
}

class _QuestionsMetadataCardState extends State<QuestionsMetadataCard> {
  late final TextEditingController _auditNumberController;
  late final TextEditingController _plannedDateController;
  late final TextEditingController _auditorNameController;
  late final TextEditingController _processNameController;
  late final TextEditingController _processCodeController;
  late final TextEditingController _departmentNameController;
  late final TextEditingController _auditeeNameController;
  late final TextEditingController _actualDateController;

  @override
  void initState() {
    super.initState();
    _auditNumberController =
        TextEditingController(text: widget.audit.auditNumber);
    _plannedDateController =
        TextEditingController(text: widget.audit.plannedDate);
    _auditorNameController =
        TextEditingController(text: widget.audit.auditorName);
    _processNameController =
        TextEditingController(text: widget.audit.processName);
    _processCodeController =
        TextEditingController(text: widget.audit.processCode);
    _departmentNameController =
        TextEditingController(text: widget.audit.departmentName);
    _auditeeNameController =
        TextEditingController(text: widget.audit.auditeeName);
    _actualDateController =
        TextEditingController(text: widget.audit.actualDate);
  }

  @override
  void didUpdateWidget(covariant QuestionsMetadataCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audit.id != widget.audit.id) {
      _auditNumberController.text = widget.audit.auditNumber;
      _plannedDateController.text = widget.audit.plannedDate;
      _auditorNameController.text = widget.audit.auditorName;
      _processNameController.text = widget.audit.processName;
      _processCodeController.text = widget.audit.processCode;
      _departmentNameController.text = widget.audit.departmentName;
      _auditeeNameController.text = widget.audit.auditeeName;
      _actualDateController.text = widget.audit.actualDate;
    }
  }

  @override
  void dispose() {
    _auditNumberController.dispose();
    _plannedDateController.dispose();
    _auditorNameController.dispose();
    _processNameController.dispose();
    _processCodeController.dispose();
    _departmentNameController.dispose();
    _auditeeNameController.dispose();
    _actualDateController.dispose();
    super.dispose();
  }

  void _emitUpdate() {
    widget.onChanged(
      widget.audit.copyWith(
        auditNumber: _auditNumberController.text,
        plannedDate: _plannedDateController.text,
        auditorName: _auditorNameController.text,
        processName: _processNameController.text,
        processCode: _processCodeController.text,
        departmentName: _departmentNameController.text,
        auditeeName: _auditeeNameController.text,
        actualDate: _actualDateController.text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 900
              ? 3
              : (constraints.maxWidth >= 560 ? 2 : 1);
          const spacing = 14.0;
          final fieldWidth =
              (constraints.maxWidth - (spacing * (columns - 1))) / columns;

          return Wrap(
            spacing: spacing,
            runSpacing: 12,
            children: [
              _LabeledField(
                width: fieldWidth,
                label: 'رقم المراجعة',
                controller: _auditNumberController,
                onChanged: (_) => _emitUpdate(),
                noteWidget: _noteBtn('audit_number', 'رقم المراجعة'),
              ),
              _DateLabeledField(
                width: fieldWidth,
                label: 'التاريخ المخطط',
                controller: _plannedDateController,
                onChanged: _emitUpdate,
                noteWidget: _noteBtn('planned_date', 'التاريخ المخطط'),
              ),
              _LabeledField(
                width: fieldWidth,
                label: 'اسم المراجع',
                controller: _auditorNameController,
                onChanged: (_) => _emitUpdate(),
                noteWidget: _noteBtn('auditor_name', 'اسم المراجع'),
              ),
              _LabeledField(
                width: fieldWidth,
                label: 'اسم العملية',
                controller: _processNameController,
                onChanged: (_) => _emitUpdate(),
                noteWidget: _noteBtn('process_name', 'اسم العملية'),
              ),
              _LabeledField(
                width: fieldWidth,
                label: 'الكود',
                controller: _processCodeController,
                textDirection: TextDirection.ltr,
                onChanged: (_) => _emitUpdate(),
                noteWidget: _noteBtn('process_code', 'الكود'),
              ),
              _LabeledField(
                width: fieldWidth,
                label: 'الجهة المراجع عليها',
                controller: _departmentNameController,
                onChanged: (_) => _emitUpdate(),
                noteWidget: _noteBtn('department_name', 'الجهة المراجع عليها'),
              ),
              _LabeledField(
                width: fieldWidth,
                label: 'اسم المراجع عليه',
                hintText: 'أدخل اسم المسؤول الذي تمت مراجعته',
                controller: _auditeeNameController,
                onChanged: (_) => _emitUpdate(),
                noteWidget: _noteBtn('auditee_name', 'اسم المراجع عليه'),
              ),
              _DateLabeledField(
                width: fieldWidth,
                label: 'التاريخ الفعلي للمراجعة',
                controller: _actualDateController,
                onChanged: _emitUpdate,
                noteWidget: _noteBtn('actual_date', 'التاريخ الفعلي للمراجعة'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _noteBtn(String key, String label) {
    return FieldNoteButton(
      isManager: widget.isManager,
      existingNote: widget.notes[key],
      fieldLabel: label,
      onSaveNote: widget.onSaveNote == null
          ? null
          : (note) => widget.onSaveNote!(key, label, note),
    );
  }
}

class _DateLabeledField extends StatelessWidget {
  final double width;
  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final Widget? noteWidget;

  const _DateLabeledField({
    required this.width,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.noteWidget,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (noteWidget != null) noteWidget!,
            ],
          ),
          const SizedBox(height: 6),
          DatePickerField(
            controller: controller,
            onChanged: onChanged,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null,
          ),
        ],
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  final double width;
  final String label;
  final String? hintText;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final TextDirection? textDirection;
  final Widget? noteWidget;

  const _LabeledField({
    required this.width,
    required this.label,
    this.hintText,
    required this.controller,
    required this.onChanged,
    this.textDirection,
    this.noteWidget,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (noteWidget != null) noteWidget!,
            ],
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            textDirection: textDirection,
            onChanged: onChanged,
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: hintText,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 11,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
