import 'package:flutter/material.dart';

import 'components.dart';

/// One answer of a question: a radio ([multi] = false) or checkbox card, the same look as the
/// onboarding quiz so every question in the app reads the same way.
class ChoiceCard extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final bool multi;
  final String? emoji;
  final String? description;
  final String? badge;

  const ChoiceCard(
    this.label, {
    super.key,
    required this.selected,
    required this.onTap,
    this.multi = false,
    this.emoji,
    this.description,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(22);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        checked: multi ? selected : null,
        inMutuallyExclusiveGroup: !multi,
        button: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: r,
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary.al(0.15) : AppColors.card,
                borderRadius: r,
                border: Border.all(
                  color: selected ? AppColors.primary : AppColors.cardBorder,
                  width: selected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  if (emoji != null) ...[
                    Text(emoji!, style: const TextStyle(fontSize: 22)),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                label,
                                style: TextStyle(
                                  color: AppColors.textPrimary,
                                  fontSize: 15,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                            if (badge != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.al(0.12),
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                child: Text(
                                  badge!,
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        if (description != null)
                          Text(
                            description!,
                            style: TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Icon(
                    multi
                        ? (selected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded)
                        : (selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded),
                    size: 22,
                    color: selected ? AppColors.primary : AppColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rupiah amount input: digits only, shown grouped as 1.250.000. [value] and [onChanged] carry plain digits.
class MoneyInput extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final String? supportingText;
  final bool isError;
  final bool autoFocus;
  final TextInputAction action;
  final EdgeInsetsGeometry padding;
  const MoneyInput({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.supportingText,
    this.isError = false,
    this.autoFocus = false,
    this.action = TextInputAction.done,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<MoneyInput> createState() => _MoneyInputState();
}

class _MoneyInputState extends State<MoneyInput> {
  late final TextEditingController _c = TextEditingController(
    text: moneyText(int.tryParse(widget.value)),
  );

  @override
  void didUpdateWidget(covariant MoneyInput old) {
    super.didUpdateWidget(old);
    // External changes (e.g. quick-pick chips) update the field; typing already matches.
    if (widget.value != digitsOnly(_c.text)) {
      final t = moneyText(int.tryParse(widget.value));
      _c.value = TextEditingValue(
        text: t,
        selection: TextSelection.collapsed(offset: t.length),
      );
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: widget.padding,
    child: AppTextField(
      controller: _c,
      label: widget.label,
      hint: '0',
      prefix: 'Rp ',
      keyboardType: TextInputType.number,
      inputFormatters: const [ThousandsFormatter()],
      onChanged: (v) => widget.onChanged(digitsOnly(v)),
      imeAction: widget.action,
      isError: widget.isError,
      supportingText: widget.supportingText,
      autoFocus: widget.autoFocus,
    ),
  );
}

/// Digits only, no leading zeros, max 15 digits.
String digitsOnly(String s) {
  final d = s
      .replaceAll(RegExp(r'[^0-9]'), '')
      .replaceFirst(RegExp(r'^0+'), '');
  return d.length > 15 ? d.substring(0, 15) : d;
}

/// Parses a grouped or plain money string to its number.
int? moneyValue(String text) => int.tryParse(digitsOnly(text));

/// Formats a number into the grouped form used by [MoneyInput].
String moneyText(num? v) {
  if (v == null || v == 0) return '';
  final digits = v.round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  return buf.toString();
}

/// One range answer of an amount question; [amount] is the rupiah estimate it stands for.
class AmountOption {
  final String emoji;
  final String label;
  final int amount;
  const AmountOption(this.emoji, this.label, this.amount);
}

/// "How much?" as radio cards with a last "exact number" card that reveals a rupiah field,
/// so nobody has to type a number they don't know precisely.
class AmountQuestion extends StatefulWidget {
  final List<AmountOption> options;
  final int? value;
  final ValueChanged<int?> onChanged;
  final String fieldLabel;
  final String exactLabel;
  const AmountQuestion({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.fieldLabel,
    this.exactLabel = 'Aku isi angka pastinya',
  });

  @override
  State<AmountQuestion> createState() => _AmountQuestionState();
}

class _AmountQuestionState extends State<AmountQuestion> {
  late bool _exact =
      widget.value != null &&
      widget.options.every((o) => o.amount != widget.value);
  late String _text = _exact ? (widget.value?.toString() ?? '') : '';

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final o in widget.options)
        ChoiceCard(
          o.label,
          emoji: o.emoji,
          selected: !_exact && widget.value == o.amount,
          onTap: () {
            setState(() => _exact = false);
            widget.onChanged(o.amount);
          },
        ),
      ChoiceCard(
        widget.exactLabel,
        emoji: '✏️',
        selected: _exact,
        onTap: () {
          setState(() => _exact = true);
          widget.onChanged(moneyValue(_text));
        },
      ),
      if (_exact)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: MoneyInput(
            value: _text,
            label: widget.fieldLabel,
            autoFocus: true,
            onChanged: (v) {
              setState(() => _text = v);
              widget.onChanged(moneyValue(v));
            },
          ),
        ),
    ],
  );
}
