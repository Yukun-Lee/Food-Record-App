import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'nutrition_ui.dart';

const waterAccent = Color(0xff26657a);

Future<int?> pickWaterVolume(
  BuildContext context, {
  required String title,
  required int? current,
  required int limit,
}) => showDialog<int>(
  context: context,
  builder: (_) =>
      _WaterVolumeDialog(title: title, current: current, limit: limit),
);

class _WaterVolumeDialog extends StatefulWidget {
  final String title;
  final int? current;
  final int limit;

  const _WaterVolumeDialog({
    required this.title,
    required this.current,
    required this.limit,
  });

  @override
  State<_WaterVolumeDialog> createState() => _WaterVolumeDialogState();
}

class _WaterVolumeDialogState extends State<_WaterVolumeDialog> {
  final form = GlobalKey<FormState>();
  late final field = TextEditingController(
    text: widget.current?.toString() ?? '',
  );

  void confirm() {
    if (form.currentState!.validate()) {
      Navigator.pop(context, int.parse(field.text.trim()));
    }
  }

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    scrollable: true,
    content: Form(
      key: form,
      child: TextFormField(
        controller: field,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        decoration: const InputDecoration(labelText: '饮水量', suffixText: 'mL'),
        validator: (text) {
          final amount = int.tryParse(text?.trim() ?? '');
          return amount == null || amount < 1 || amount > widget.limit
              ? '请输入 1 到 ${widget.limit} 的整数'
              : null;
        },
        onFieldSubmitted: (_) => confirm(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(onPressed: confirm, child: const Text('保存')),
    ],
  );
}

class WaterTrackingCard extends StatefulWidget {
  final Api api;
  final DateTime day;
  final Map data;
  final bool enabled;
  final bool compact;
  final void Function(String day, Map updates, {required bool recorded})
  onChanged;

  const WaterTrackingCard({
    super.key,
    required this.api,
    required this.day,
    required this.data,
    required this.enabled,
    required this.compact,
    required this.onChanged,
  });

  @override
  State<WaterTrackingCard> createState() => _WaterTrackingCardState();
}

class _WaterTrackingCardState extends State<WaterTrackingCard>
    with SingleTickerProviderStateMixin {
  late final splash = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool saving = false;
  String? pendingId;
  int? pendingAmount;

  int get serving => (widget.data['serving_ml'] as num).toInt();

  @override
  void dispose() {
    splash.dispose();
    super.dispose();
  }

  void reportError(Object error, {bool retry = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(retry ? '饮水保存待确认，请点击重试核对本次记录' : error.toString())),
    );
  }

  Future<void> recordDrink() async {
    if (saving || !widget.enabled) return;
    final day = dayKey(widget.day);
    final changed = widget.onChanged;
    final random = Random.secure();
    final id =
        pendingId ??
        [for (var i = 0; i < 4; i++) random.nextInt(1 << 30).toRadixString(16)]
            .join('-');
    final amount = pendingAmount ?? serving;
    setState(() => saving = true);
    try {
      final response = await widget.api.request('POST', '/water/drinks', {
        'day': day,
        'request_id': id,
        'amount_ml': amount,
      }) as Map;
      changed(day, response, recorded: true);
      pendingId = null;
      pendingAmount = null;
      if (mounted && !MediaQuery.disableAnimationsOf(context)) {
        splash.forward(from: 0);
      }
    } catch (error) {
      if (!mounted) return;
      final retry =
          error is ApiError && (error.status == 0 || error.status >= 500);
      pendingId = retry ? id : null;
      pendingAmount = retry ? amount : null;
      reportError(error, retry: retry);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> editServing() async {
    final amount = await pickWaterVolume(
      context,
      title: '每次快捷饮水量',
      current: serving,
      limit: 10000,
    );
    if (amount == null || !mounted || saving) return;
    final day = dayKey(widget.day);
    final changed = widget.onChanged;
    setState(() => saving = true);
    try {
      final response = await widget.api.request('PUT', '/water/serving', {
        'amount_ml': amount,
      }) as Map;
      changed(day, response, recorded: false);
    } catch (error) {
      if (mounted) reportError(error);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.data['total_ml'] as num;
    final goal = widget.data['goal_ml'] as num?;
    final compact = widget.compact;
    final narrow = MediaQuery.sizeOf(context).width < 500;
    final decoration = BoxDecoration(
      color: const Color(0xffedf4f4),
      borderRadius: BorderRadius.circular(compact ? 12 : 17),
      border: Border.all(color: const Color(0xffd7e6e7)),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          flex: compact ? 5 : 3,
          child: DecoratedBox(
            key: const ValueKey('water-amount-panel'),
            decoration: decoration,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '饮水记录',
                    style: TextStyle(
                      color: waterAccent,
                      fontSize: compact ? 10 : 13,
                      height: 1.15,
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text.rich(
                        TextSpan(
                          text: '$total',
                          children: [
                            TextSpan(
                              text: goal == null ? ' mL · 未设目标' : ' / $goal mL',
                              style: TextStyle(
                                color: nutritionMuted,
                                fontSize: compact ? 10 : 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        key: const ValueKey('water-total'),
                        style: TextStyle(
                          fontSize: compact ? 16 : 23,
                          fontWeight: FontWeight.w700,
                          color: waterAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SizedBox(width: compact ? 8 : 12),
        Expanded(
          flex: compact ? 4 : 2,
          child: LayoutBuilder(
            key: const ValueKey('water-actions-panel'),
            builder: (context, constraints) {
              final tight = constraints.maxWidth < 150;
              final canRecord = !saving && widget.enabled;
              final label = saving
                  ? '保存中'
                  : pendingId == null
                  ? '+ $serving mL'
                  : '重试 + $pendingAmount mL';
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: tight ? 0 : 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: FilledButton(
                        key: const ValueKey('record-water'),
                        onPressed: canRecord ? recordDrink : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xff126b80),
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.symmetric(
                            horizontal: tight ? 10 : 21,
                          ),
                          minimumSize: Size.zero,
                          fixedSize: Size.fromHeight(
                            constraints.maxHeight * .8,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ExcludeSemantics(
                                child: CustomPaint(
                                  key: const ValueKey('water-button-artwork'),
                                  size: Size.square(
                                    (tight ? 20.0 : 24.0) + (narrow ? 3 : 0),
                                  ),
                                  painter: _WaterDropPainter(
                                    splash,
                                    enabled: canRecord,
                                  ),
                                ),
                              ),
                              SizedBox(width: tight ? 4 : 6),
                              Text(
                                label,
                                style: TextStyle(
                                  fontSize:
                                      (compact ? 11.0 : 13.0) +
                                      (narrow ? 1 : 0),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: tight ? 6 : 10),
                    IconButton(
                      tooltip: '设置快捷饮水量',
                      onPressed: saving || pendingId != null
                          ? null
                          : editServing,
                      style: IconButton.styleFrom(
                        foregroundColor: waterAccent,
                        minimumSize: Size.square(tight ? 32 : 42),
                        padding: const EdgeInsets.all(4),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: Icon(Icons.tune, size: compact ? 20 : 23),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _WaterDropPainter extends CustomPainter {
  final Animation<double> splash;
  final bool enabled;

  _WaterDropPainter(this.splash, {required this.enabled})
    : super(repaint: splash);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);

    final bounce = sin(pi * splash.value);
    final water = Paint()
      ..color = enabled
          ? const Color(0xffa9ebf4)
          : waterAccent.withValues(alpha: .45);
    final shine = Paint()
      ..color = enabled ? const Color(0xfff0fdff) : const Color(0xffedf4f4)
      ..strokeWidth = 1.35
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    canvas.save();
    canvas.translate(0, -1.8 * bounce);
    final drop = Path()
      ..moveTo(10.5, 3.2)
      ..cubicTo(9.6, 5.1, 4.1, 10.1, 4.1, 14.9)
      ..cubicTo(4.1, 18.6, 6.9, 21.1, 10.5, 21.1)
      ..cubicTo(14.1, 21.1, 16.9, 18.6, 16.9, 14.9)
      ..cubicTo(16.9, 10.1, 11.4, 5.1, 10.5, 3.2)
      ..close();
    canvas.drawPath(drop, water);
    final glint = Path()
      ..moveTo(7.8, 12.3)
      ..quadraticBezierTo(6.2, 15, 7.8, 16.9);
    canvas.drawPath(glint, shine);
    canvas.restore();

    canvas.drawCircle(Offset(18.6 + bounce, 6.0 - 2.3 * bounce), 1.55, shine);
    canvas.drawCircle(
      Offset(21.2 + .7 * bounce, 11.0 - 1.2 * bounce),
      1.05,
      water,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _WaterDropPainter oldDelegate) =>
      enabled != oldDelegate.enabled || splash != oldDelegate.splash;
}
