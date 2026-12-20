import 'package:flutter/material.dart';

import '../../../../core/sync/review_workflow_models.dart';
import '../../../../core/utils/app_theme.dart';
import '../../../../core/widgets/evidence_field.dart';
import '../../../../core/widgets/field_note_button.dart';
import '../../domain/entities/question_item_entity.dart';
import 'compliance_toggle_row.dart';

class QuestionDesktopRow extends StatefulWidget {
  final QuestionItemEntity item;
  final ValueChanged<QuestionItemEntity> onUpdate;
  final VoidCallback onDelete;
  final bool isManager;
  final Map<String, ReviewNote> notes;
  final void Function(String fieldKey, String fieldLabel, String note)?
      onSaveNote;

  const QuestionDesktopRow({
    super.key,
    required this.item,
    required this.onUpdate,
    required this.onDelete,
    this.isManager = false,
    this.notes = const {},
    this.onSaveNote,
  });

  @override
  State<QuestionDesktopRow> createState() => _QuestionDesktopRowState();
}

class _QuestionDesktopRowState extends State<QuestionDesktopRow> {
  late final TextEditingController _reqController;
  late final TextEditingController _evidenceController;

  @override
  void initState() {
    super.initState();
    _reqController = TextEditingController(text: widget.item.requirement);
    _evidenceController =
        TextEditingController(text: widget.item.physicalEvidence);
  }

  @override
  void didUpdateWidget(covariant QuestionDesktopRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.item.requirement != widget.item.requirement &&
        _reqController.text != widget.item.requirement) {
      _reqController.text = widget.item.requirement;
    }
    if (oldWidget.item.physicalEvidence != widget.item.physicalEvidence &&
        _evidenceController.text != widget.item.physicalEvidence) {
      _evidenceController.text = widget.item.physicalEvidence;
    }
  }

  @override
  void dispose() {
    _reqController.dispose();
    _evidenceController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 68,
            child: Text(
              '${widget.item.itemNumber}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reqController,
                      maxLines: null,
                      onChanged: (v) =>
                          widget.onUpdate(widget.item.copyWith(requirement: v)),
                      style: const TextStyle(fontSize: 13),
                      decoration: const InputDecoration(
                        hintText: 'أدخل البند / المتطلب...',
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  _noteBtn(
                    'item_${widget.item.itemNumber}_requirement',
                    'المتطلب - البند ${widget.item.itemNumber}',
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 225,
            child: Row(
              children: [
                Expanded(
                  child: ComplianceToggleRow(
                    isCompliant: widget.item.isCompliant,
                    onSelect: (value) {
                      widget.onUpdate(
                        widget.item.isCompliant == value
                            ? widget.item.copyWith(clearCompliance: true)
                            : widget.item.copyWith(isCompliant: value),
                      );
                    },
                  ),
                ),
                _noteBtn(
                  'item_${widget.item.itemNumber}_compliance',
                  'المطابقة - البند ${widget.item.itemNumber}',
                ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: EvidenceField(
                      rawValue: widget.item.physicalEvidence,
                      onChanged: (v) {
                        _evidenceController.text = v;
                        widget.onUpdate(
                          widget.item.copyWith(physicalEvidence: v),
                        );
                      },
                    ),
                  ),
                  _noteBtn(
                    'item_${widget.item.itemNumber}_evidence',
                    'الدليل المادي - البند ${widget.item.itemNumber}',
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: IconButton(
              onPressed: widget.onDelete,
              tooltip: 'حذف البند',
              icon: const Icon(
                Icons.delete_outline,
                color: AppColors.dangerRed,
                size: 20,
              ),
            ),
          ),
        ],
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
