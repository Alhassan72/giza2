import 'package:flutter/material.dart';

import '../../../../core/utils/app_theme.dart';
import '../../../../core/widgets/date_picker_field.dart';

String? _requiredValidator(String? v) =>
    (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null;

class ReportInputField extends StatelessWidget {
  final double width;
  final String label;
  final String? hint;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final TextDirection? textDirection;
  final Widget? noteWidget;

  const ReportInputField({
    super.key,
    required this.width,
    required this.label,
    this.hint,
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
                    fontSize: 12.5,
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
            validator: _requiredValidator,
            onChanged: (_) => onChanged(),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: hint,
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

class ReportDateField extends StatelessWidget {
  final double width;
  final String label;
  final TextEditingController controller;
  final VoidCallback onChanged;
  final Widget? noteWidget;

  const ReportDateField({
    super.key,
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
                    fontSize: 12.5,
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
            validator: _requiredValidator,
          ),
        ],
      ),
    );
  }
}

class ReportTextArea extends StatelessWidget {
  final String label;
  final String hint;
  final TextEditingController controller;
  final int minLines;
  final VoidCallback onChanged;
  final Widget? noteWidget;

  const ReportTextArea({
    super.key,
    required this.label,
    required this.hint,
    required this.controller,
    required this.minLines,
    required this.onChanged,
    this.noteWidget,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (noteWidget != null) noteWidget!,
          ],
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          minLines: minLines,
          maxLines: null,
          validator: _requiredValidator,
          onChanged: (_) => onChanged(),
          style: const TextStyle(fontSize: 13, height: 1.5),
          decoration: InputDecoration(hintText: hint, alignLabelWithHint: true),
        ),
      ],
    );
  }
}
