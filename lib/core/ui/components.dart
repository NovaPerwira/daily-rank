import 'package:flutter/cupertino.dart'
    show
        CupertinoAlertDialog,
        CupertinoDialogAction,
        CupertinoIcons,
        showCupertinoDialog;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'shapes.dart';

export 'shapes.dart';
export '../theme/app_colors.dart';

const Curve easeOutCubic = Cubic(0.33, 1, 0.68, 1);
const Curve easeOutBack = Cubic(0.34, 1.56, 0.64, 1);

/// Coloured glow (BoxShadow with a colour).
List<BoxShadow> glow(
  Color color,
  double radius, {
  Offset offset = Offset.zero,
}) {
  if (color.a <= 0) return const [];
  return [BoxShadow(color: color, blurRadius: radius, offset: offset)];
}

/// iOS-style press feedback: shrinks slightly and dims while held, light haptic on tap.
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool haptic;
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.96,
    this.haptic = true,
  });

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null || widget.onLongPress != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => _set(true) : null,
      onTapCancel: enabled ? () => _set(false) : null,
      onTapUp: enabled ? (_) => _set(false) : null,
      onTap: widget.onTap == null
          ? null
          : () {
              if (widget.haptic) HapticFeedback.selectionClick();
              widget.onTap!();
            },
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? 0.85 : 1,
          duration: const Duration(milliseconds: 120),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Count-up number: animates from the previous value to the new one.
class AnimatedCount extends StatelessWidget {
  final double value;
  final String Function(double) format;
  final TextStyle style;
  const AnimatedCount({
    super.key,
    required this.value,
    required this.format,
    required this.style,
  });

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: value),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (_, v, _) => Text(
      format(v),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    ),
  );
}

/// Rounded container with fill + border, the most common decoration in the app.
class AppCard extends StatelessWidget {
  final Widget child;
  final double radius;
  final Color? color;
  final Gradient? gradient;
  final Color? border;
  final bool noBorder;
  final double borderWidth;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final List<BoxShadow>? shadows;

  const AppCard({
    super.key,
    required this.child,
    this.radius = 16,
    this.color,
    this.gradient,
    this.border,
    this.noBorder = false,
    this.borderWidth = 1,
    this.padding = const EdgeInsets.all(16),
    this.margin,
    this.onTap,
    this.shadows,
  });

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final Gradient? g = gradient ?? (color == null ? Gradients.card : null);
    final deco = BoxDecoration(
      color: g == null ? color : null,
      gradient: g,
      borderRadius: r,
      border: noBorder
          ? null
          : Border.all(
              color: border ?? AppColors.cardBorder,
              width: borderWidth,
            ),
      boxShadow: shadows ?? softShadow(),
    );
    Widget w = Container(decoration: deco, padding: padding, child: child);
    if (onTap != null) w = Pressable(onTap: onTap, scale: 0.98, child: w);
    if (margin != null) w = Padding(padding: margin!, child: w);
    return w;
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  final Color? color;
  final double fontSize;
  final double letterSpacing;
  final FontWeight weight;
  const SectionLabel(
    this.text, {
    super.key,
    this.color,
    this.fontSize = 12,
    this.letterSpacing = 0.4,
    this.weight = FontWeight.w600,
  });

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(
      color: color ?? AppColors.textSecondary,
      fontSize: fontSize,
      fontWeight: weight,
      letterSpacing: letterSpacing,
    ),
  );
}

/// "▌ TITLE" header with a coloured accent bar.
class AccentHeader extends StatelessWidget {
  final String title;
  final Color color;
  final double letterSpacing;
  final Widget? trailing;
  const AccentHeader(
    this.title, {
    super.key,
    required this.color,
    this.letterSpacing = 1.5,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: TextStyle(
            color: AppColors.textPrimary,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (trailing != null) trailing!,
    ],
  );
}

class SheetHandle extends StatelessWidget {
  final double width;
  const SheetHandle({super.key, this.width = 36});
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: width,
      height: 4,
      decoration: BoxDecoration(
        color: AppColors.cardBorder,
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

/// Animated horizontal progress bar with optional gradient + glow.
class AppProgressBar extends StatelessWidget {
  final double progress;
  final Color? color;
  final Color? track;
  final double height;
  final List<Color>? gradient;
  final Color? glowColor;
  final int durationMs;
  const AppProgressBar({
    super.key,
    required this.progress,
    this.color,
    this.track,
    this.height = 6,
    this.gradient,
    this.glowColor,
    this.durationMs = 800,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    final target = progress.isNaN ? 0.0 : progress.clamp(0.0, 1.0);
    final r = BorderRadius.circular(height);
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: track ?? AppColors.cardBorder,
        borderRadius: r,
      ),
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target),
        duration: Duration(milliseconds: durationMs),
        curve: easeOutCubic,
        builder: (context, v, _) => Align(
          alignment: Alignment.centerLeft,
          child: v <= 0
              ? const SizedBox.shrink()
              : FractionallySizedBox(
                  widthFactor: v,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: r,
                      color: gradient == null ? c : null,
                      gradient: gradient == null
                          ? null
                          : LinearGradient(colors: gradient!),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Primary filled button.
class PrimaryButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool enabled;
  final bool loading;
  final Color? color;
  final Color? contentColor;
  final double height;
  final double radius;
  final double fontSize;
  final double? letterSpacing;
  final Widget? leading;
  final bool expand;

  const PrimaryButton(
    this.text, {
    super.key,
    required this.onPressed,
    this.enabled = true,
    this.loading = false,
    this.color,
    this.contentColor,
    this.height = 50,
    this.radius = 10,
    this.fontSize = 16,
    this.letterSpacing,
    this.leading,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    final fg = contentColor ?? AppColors.onPrimary;
    final active = enabled || loading;
    final shape = BorderRadius.circular(radius);
    final Gradient fill = active
        ? LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c, c],
          )
        : LinearGradient(colors: [AppColors.fill, AppColors.fill]);
    final canTap = enabled && !loading && onPressed != null;
    final btn = Pressable(
      onTap: canTap ? onPressed : null,
      scale: 0.97,
      child: Container(
        decoration: BoxDecoration(
          gradient: fill,
          borderRadius: shape,
          border: active ? null : Border.all(color: AppColors.cardBorder),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            // heightFactor keeps the button at minHeight under loose constraints (e.g. bottomNavigationBar).
            child: Center(
              heightFactor: 1,
              child: loading
                  ? SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: fg,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (leading != null) ...[
                          IconTheme(
                            data: IconThemeData(color: fg),
                            child: leading!,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text(
                            text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: enabled ? fg : AppColors.textMuted,
                              fontSize: fontSize,
                              fontWeight: FontWeight.w700,
                              letterSpacing: letterSpacing,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

/// Tinted button: coloured fill instead of an outline.
class TonalButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final bool enabled;
  final Color? color;
  final Widget? leading;
  final bool expand;
  const TonalButton(
    this.text, {
    super.key,
    required this.onPressed,
    this.enabled = true,
    this.color,
    this.leading,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    final shape = BorderRadius.circular(12);
    final btn = Pressable(
      onTap: enabled ? onPressed : null,
      scale: 0.97,
      child: Container(
        constraints: const BoxConstraints(minHeight: 50),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(color: c.al(0.12), borderRadius: shape),
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (leading != null) ...[
                IconTheme(
                  data: IconThemeData(color: c),
                  child: leading!,
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: enabled ? c : AppColors.textMuted,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return expand ? SizedBox(width: double.infinity, child: btn) : btn;
  }
}

class AppTextButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final Color? color;
  final bool enabled;
  final double fontSize;
  final FontWeight weight;
  const AppTextButton(
    this.text, {
    super.key,
    required this.onPressed,
    this.color,
    this.enabled = true,
    this.fontSize = 17,
    this.weight = FontWeight.w400,
  });

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: enabled ? onPressed : null,
    child: Text(
      text,
      style: TextStyle(
        color: enabled ? (color ?? AppColors.primary) : AppColors.textMuted,
        fontSize: fontSize,
        fontWeight: weight,
      ),
    ),
  );
}

/// Digits are shown grouped as 1.250.000 while the stored text stays plain digits.
class ThousandsFormatter extends TextInputFormatter {
  const ThousandsFormatter();
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final trimmed = digits.replaceFirst(RegExp(r'^0+'), '');
    final limited = trimmed.length > 15 ? trimmed.substring(0, 15) : trimmed;
    final buf = StringBuffer();
    for (var i = 0; i < limited.length; i++) {
      if (i > 0 && (limited.length - i) % 3 == 0) buf.write('.');
      buf.write(limited[i]);
    }
    final out = buf.toString();
    return TextEditingValue(
      text: out,
      selection: TextSelection.collapsed(offset: out.length),
    );
  }
}

/// TextField matching the app's input decoration (filled card, rounded, focus outline).
class AppTextField extends StatelessWidget {
  final TextEditingController? controller;
  final String? initialValue;
  final ValueChanged<String>? onChanged;
  final String? label;
  final String? hint;
  final String? prefix;
  final String? suffix;
  final Widget? leadingIcon;
  final Widget? trailingIcon;
  final TextInputType keyboardType;
  final bool singleLine;
  final int minLines;
  final int? maxLines;
  final bool obscure;
  final Color? focusColor;
  final Color? containerColor;
  final double radius;
  final bool isError;
  final String? supportingText;
  final bool enabled;
  final bool autoFocus;
  final TextInputAction? imeAction;
  final VoidCallback? onSubmitted;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;
  final FocusNode? focusNode;
  final TextStyle? textStyle;
  final TextCapitalization textCapitalization;

  const AppTextField({
    super.key,
    this.controller,
    this.initialValue,
    this.onChanged,
    this.label,
    this.hint,
    this.prefix,
    this.suffix,
    this.leadingIcon,
    this.trailingIcon,
    this.keyboardType = TextInputType.text,
    this.singleLine = true,
    this.minLines = 1,
    this.maxLines,
    this.obscure = false,
    this.focusColor,
    this.containerColor,
    this.radius = 12,
    this.isError = false,
    this.supportingText,
    this.enabled = true,
    this.autoFocus = false,
    this.imeAction,
    this.onSubmitted,
    this.inputFormatters,
    this.maxLength,
    this.focusNode,
    this.textStyle,
    this.textCapitalization = TextCapitalization.none,
  });

  @override
  Widget build(BuildContext context) {
    final focus = focusColor ?? AppColors.primary;
    final container =
        containerColor ??
        (AppColors.palette.isDark ? AppColors.card : const Color(0xFFF6F6FC));
    OutlineInputBorder b(Color c, [double w = 1.2]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(radius),
      borderSide: BorderSide(color: c, width: w),
    );
    return TextFormField(
      controller: controller,
      initialValue: controller == null ? initialValue : null,
      onChanged: onChanged,
      enabled: enabled,
      autofocus: autoFocus,
      focusNode: focusNode,
      obscureText: obscure,
      keyboardType: singleLine ? keyboardType : TextInputType.multiline,
      textInputAction:
          imeAction ??
          (singleLine ? TextInputAction.next : TextInputAction.newline),
      textCapitalization: textCapitalization,
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      minLines: obscure ? 1 : minLines,
      maxLines: obscure ? 1 : (maxLines ?? (singleLine ? 1 : null)),
      maxLength: maxLength,
      inputFormatters: inputFormatters,
      cursorColor: focus,
      style: textStyle ?? TextStyle(color: AppColors.textPrimary, fontSize: 16),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: TextStyle(color: AppColors.textMuted),
        prefixText: prefix,
        prefixStyle: TextStyle(
          color: AppColors.textSecondary,
          fontWeight: FontWeight.w600,
          fontSize: 16,
        ),
        suffixText: suffix,
        suffixStyle: TextStyle(color: AppColors.textSecondary),
        prefixIcon: leadingIcon,
        suffixIcon: trailingIcon,
        helperText: isError ? null : supportingText,
        helperStyle: TextStyle(color: AppColors.textMuted),
        errorText: isError ? (supportingText ?? '') : null,
        errorStyle: TextStyle(color: AppColors.danger),
        filled: true,
        fillColor: container,
        counterText: '',
        labelStyle: TextStyle(color: AppColors.textSecondary),
        floatingLabelStyle: TextStyle(color: focus),
        enabledBorder: b(Colors.transparent),
        disabledBorder: b(Colors.transparent),
        focusedBorder: b(focus, 1.4),
        errorBorder: b(AppColors.danger),
        focusedErrorBorder: b(AppColors.danger, 1.6),
      ),
    );
  }
}

/// Top bar with iOS-style back chevron.
class AppTopBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final VoidCallback? onBack;
  final List<Widget> actions;
  final bool centered;
  final Color? containerColor;
  final Widget? titleContent;
  const AppTopBar(
    this.title, {
    super.key,
    this.onBack,
    this.actions = const [],
    this.centered = true,
    this.containerColor,
    this.titleContent,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final bg = containerColor ?? AppColors.background;
    return AppBar(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: centered,
      automaticallyImplyLeading: false,
      leading: onBack == null
          ? null
          : IconButton(
              tooltip: 'Kembali',
              onPressed: onBack,
              icon: Icon(
                CupertinoIcons.back,
                color: AppColors.primary,
                size: 26,
              ),
            ),
      title:
          titleContent ??
          Text(
            title,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
      actions: actions,
    );
  }
}

/// Entrance animation: fade + slide.
class Appear extends StatefulWidget {
  final Widget child;
  final int delayMs;
  final int durationMs;
  final double slideY;
  final double slideX;
  final double scaleFrom;
  const Appear({
    super.key,
    required this.child,
    this.delayMs = 0,
    this.durationMs = 400,
    this.slideY = 0,
    this.slideX = 0,
    this.scaleFrom = 1,
  });

  @override
  State<Appear> createState() => _AppearState();
}

class _AppearState extends State<Appear> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.durationMs),
  );
  late final Animation<double> _p = CurvedAnimation(
    parent: _c,
    curve: Curves.fastOutSlowIn,
  );

  @override
  void initState() {
    super.initState();
    if (widget.delayMs > 0) {
      Future.delayed(Duration(milliseconds: widget.delayMs), () {
        if (mounted) _c.forward();
      });
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _p,
    child: widget.child,
    builder: (context, child) {
      final v = _p.value;
      final s = widget.scaleFrom + (1 - widget.scaleFrom) * v;
      return Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: FractionalTranslation(
          translation: Offset((1 - v) * widget.slideX, (1 - v) * widget.slideY),
          child: s == 1 ? child : Transform.scale(scale: s, child: child),
        ),
      );
    },
  );
}

/// Small rounded badge with tinted background and border.
class Pill extends StatelessWidget {
  final String text;
  final Color color;
  final double fontSize;
  final FontWeight weight;
  final double radius;
  final double bgAlpha;
  final double? borderAlpha;
  final EdgeInsetsGeometry padding;
  final double? letterSpacing;
  const Pill(
    this.text, {
    super.key,
    required this.color,
    this.fontSize = 11,
    this.weight = FontWeight.w700,
    this.radius = 20,
    this.bgAlpha = 0.12,
    this.borderAlpha = 0.4,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    this.letterSpacing,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: color.al(bgAlpha),
      borderRadius: BorderRadius.circular(radius),
      border: borderAlpha == null
          ? null
          : Border.all(color: color.al(borderAlpha!)),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: weight,
        letterSpacing: letterSpacing,
      ),
    ),
  );
}

class AppDivider extends StatelessWidget {
  final Color? color;
  final double thickness;
  const AppDivider({super.key, this.color, this.thickness = 0.5});
  @override
  Widget build(BuildContext context) => Container(
    height: thickness,
    width: double.infinity,
    color: color ?? AppColors.cardBorder,
  );
}

class CircleCheck extends StatelessWidget {
  final bool checked;
  final Color? color;
  final double size;
  final Color? idleBorder;
  final VoidCallback? onTap;
  const CircleCheck({
    super.key,
    required this.checked,
    this.color,
    this.size = 26,
    this.idleBorder,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.xpGreen;
    final circle = AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: checked ? c : c.al(0),
        border: Border.all(
          color: checked ? c : (idleBorder ?? AppColors.textMuted),
          width: 2,
        ),
      ),
      child: checked
          ? Icon(Icons.check_rounded, color: Colors.white, size: size * 0.55)
          : null,
    );
    if (onTap == null) return circle;
    return Semantics(
      checked: checked,
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Padding(padding: const EdgeInsets.all(11), child: circle),
      ),
    );
  }
}

/// Tinted rounded-square icon chip.
class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color? color;
  final double size;
  final double iconSize;
  final double? radius;
  const IconBadge(
    this.icon, {
    super.key,
    this.color,
    this.size = 36,
    this.iconSize = 20,
    this.radius,
  });

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.primary;
    final r = BorderRadius.circular(radius ?? size / 2);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: c.al(0.10), borderRadius: r),
      child: Icon(icon, color: c, size: iconSize),
    );
  }
}

/// Switch styled like the rest of the app.
class AppSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Color? activeColor;
  const AppSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) => Switch.adaptive(
    value: value,
    onChanged: onChanged == null
        ? null
        : (v) {
            HapticFeedback.selectionClick();
            onChanged!(v);
          },
    activeTrackColor: activeColor ?? AppColors.xpGreen,
    activeThumbColor: Colors.white,
  );
}

/// Pill segmented control, e.g. Today / Upcoming or theme mode.
class SegmentedPills<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;
  final IconData Function(T)? icon;
  const SegmentedPills({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelect,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final idx = options.indexOf(selected).clamp(0, options.length - 1);
    return Container(
      // 48 high so every segment is a full-size tap target; the lit pill sits 3 px inside it.
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: AppColors.fill,
        borderRadius: BorderRadius.circular(13),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final w = c.maxWidth / options.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                left: idx * w,
                top: 3,
                bottom: 3,
                width: w,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.palette.isDark
                        ? AppColors.card
                        : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.al(0.10),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final o in options)
                    Expanded(
                      child: Semantics(
                        selected: o == selected,
                        button: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            onSelect(o);
                          },
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (icon != null) ...[
                                  Icon(
                                    icon!(o),
                                    size: 16,
                                    color: o == selected
                                        ? AppColors.textPrimary
                                        : AppColors.textMuted,
                                  ),
                                  const SizedBox(width: 5),
                                ],
                                Flexible(
                                  child: Text(
                                    label(o),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: o == selected
                                          ? AppColors.textPrimary
                                          : AppColors.textSecondary,
                                      fontSize: 13,
                                      fontWeight: o == selected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Filter chips row.
class ChipRow<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelect;
  const ChipRow({
    super.key,
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final o in options)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: () => onSelect(o),
              child: Container(
                constraints: const BoxConstraints(minHeight: 40),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: o == selected ? Gradients.primary : null,
                  color: o == selected ? null : AppColors.card,
                  borderRadius: BorderRadius.circular(40),
                  border: Border.all(
                    color: o == selected
                        ? AppColors.primary
                        : AppColors.textMuted.al(0.45),
                    width: 1.3,
                  ),
                ),
                child: Text(
                  label(o),
                  style: TextStyle(
                    color: o == selected
                        ? AppColors.onPrimary
                        : AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: o == selected
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Carousel dots: active dot is a mint pill.
class PagerDots extends StatelessWidget {
  final int count;
  final int current;
  final Color? activeColor;
  const PagerDots({
    super.key,
    required this.count,
    required this.current,
    this.activeColor,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      for (var i = 0; i < count; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 3),
          width: i == current ? 18 : 6,
          height: 6,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            gradient: i == current
                ? LinearGradient(
                    colors: [
                      AppColors.primaryLight,
                      activeColor ?? AppColors.primary,
                    ],
                  )
                : LinearGradient(
                    colors: [
                      AppColors.textMuted.al(0.4),
                      AppColors.textMuted.al(0.4),
                    ],
                  ),
          ),
        ),
    ],
  );
}

/// Sheet helper: modal bottom sheet with the app's rounded top and optional scroll-controlled height.
Future<T?> showAppSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool dismissible = true,
  Color? backgroundColor,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true, // above the shell bottom bar
    isScrollControlled: isScrollControlled,
    isDismissible: dismissible,
    useSafeArea: true,
    backgroundColor: backgroundColor ?? AppColors.card,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: builder(ctx),
    ),
  );
}

/// Simple confirm dialog; returns true when confirmed.
Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Ya',
  String cancelLabel = 'Batal',
  bool destructive = false,
}) async {
  final r = await showCupertinoDialog<bool>(
    context: context,
    builder: (ctx) => CupertinoAlertDialog(
      title: Text(title),
      content: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(message),
      ),
      actions: [
        CupertinoDialogAction(
          onPressed: () => Navigator.pop(ctx, false),
          child: Text(cancelLabel),
        ),
        CupertinoDialogAction(
          isDestructiveAction: destructive,
          isDefaultAction: !destructive,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return r == true;
}

/// Text filled with a gradient (big balance, highlighted titles).
class GradientText extends StatelessWidget {
  final String text;
  final Gradient gradient;
  final TextStyle? style;
  final TextAlign? textAlign;
  const GradientText(
    this.text, {
    super.key,
    required this.gradient,
    this.style,
    this.textAlign,
  });

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.srcIn,
    shaderCallback: (rect) =>
        gradient.createShader(Rect.fromLTWH(0, 0, rect.width, rect.height)),
    child: Text(
      text,
      textAlign: textAlign,
      style: (style ?? const TextStyle()).copyWith(color: Colors.white),
    ),
  );
}

/// Inline error banner used by forms.
class ErrorBanner extends StatelessWidget {
  final String message;
  const ErrorBanner(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Appear(
    slideY: -0.2,
    durationMs: 300,
    child: Semantics(
      liveRegion: true,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.danger.al(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.danger.al(0.3)),
        ),
        child: Row(
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: AppColors.danger,
              size: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: AppColors.danger, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Centered page-level spinner.
class LoadingBox extends StatelessWidget {
  const LoadingBox({super.key});
  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.background,
    alignment: Alignment.center,
    child: const CircularProgressIndicator(),
  );
}

/// Bottom sheet with a title, used for short forms. [builder] supplies the body.
Future<T?> showFormSheet<T>(
  BuildContext context,
  String title, {
  required WidgetBuilder builder,
}) => showAppSheet<T>(
  context,
  backgroundColor: AppColors.surface,
  builder: (ctx) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: Icon(Icons.close_rounded, color: AppColors.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          builder(ctx),
        ],
      ),
    ),
  ),
);
