import 'dart:math' as math;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'nutrition_ui.dart';

class MealCarousel extends StatefulWidget {
  final Api api;
  final List<dynamic> meals;
  final int? selectedId;
  final ValueChanged<Map<String, dynamic>> onEdit, onDelete;
  const MealCarousel(
      {super.key,
      required this.api,
      required this.meals,
      required this.onEdit,
      required this.onDelete,
      this.selectedId});
  @override
  State<MealCarousel> createState() => _MealCarouselState();
}

class _MealCarouselState extends State<MealCarousel>
    with SingleTickerProviderStateMixin {
  late final AnimationController transition;
  int index = 0;
  double dragDistance = 0;
  @override
  void initState() {
    super.initState();
    index = math.max(
        0, widget.meals.indexWhere((m) => m['id'] == widget.selectedId));
    transition = AnimationController.unbounded(
      vsync: this,
      value: index.toDouble(),
      duration: const Duration(milliseconds: 240),
      animationBehavior: AnimationBehavior.normal,
    );
  }

  @override
  void didUpdateWidget(covariant MealCarousel old) {
    super.didUpdateWidget(old);
    if (widget.meals.isEmpty) {
      index = 0;
      transition.value = 0;
      return;
    }
    final previousId = old.meals.isEmpty
        ? null
        : old.meals[index.clamp(0, old.meals.length - 1)]['id'];
    final id =
        widget.selectedId != old.selectedId ? widget.selectedId : previousId;
    var next = widget.meals.indexWhere((m) => m['id'] == id);
    if (next < 0) next = index.clamp(0, widget.meals.length - 1);
    if (next == index && widget.meals[next]['id'] == previousId) return;
    index = next;
    transition.value = index.toDouble();
  }

  @override
  void dispose() {
    transition.dispose();
    super.dispose();
  }

  void turnPage(int direction) {
    if (widget.meals.length < 2) return;
    final next = (index + direction).clamp(0, widget.meals.length - 1);
    if (next == index) return;
    // A new swipe starts from the last committed page, even during animation.
    transition.value = index.toDouble();
    index = next;
    transition.animateTo(index.toDouble(), curve: Curves.easeOutCubic);
  }

  void finishSwipe(DragEndDetails details) {
    final distance = dragDistance;
    dragDistance = 0;
    final velocity = details.primaryVelocity ?? 0;
    final flick = distance.abs() >= 18 &&
        velocity.abs() >= 550 &&
        velocity.sign == distance.sign;
    if (distance.abs() >= 44 || flick) {
      turnPage(distance < 0 ? 1 : -1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.meals.length;
    if (count == 0) return const SizedBox.expand();
    final cards = <int, Widget>{};
    final deck = GestureDetector(
      key: const ValueKey('meal-deck-swipe'),
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onHorizontalDragStart: count > 1 ? (_) => dragDistance = 0 : null,
      onHorizontalDragUpdate: count > 1
          ? (details) => dragDistance += details.primaryDelta ?? 0
          : null,
      onHorizontalDragEnd: count > 1 ? finishSwipe : null,
      child: AnimatedBuilder(
        animation: transition,
        builder: (context, _) {
          final page = transition.value.clamp(0.0, count - 1.0);
          final front = page.round();
          final visible = [
            for (var i = math.max(0, page.floor() - 1);
                i <= math.min(page.ceil() + 1, count - 1);
                i++)
              if (i != front && (i - page).abs() < 1.5) i,
            front,
          ];
          return Semantics(
            label: '餐食卡片，左右滑动切换',
            onIncrease: index < count - 1 ? () => turnPage(1) : null,
            onDecrease: index > 0 ? () => turnPage(-1) : null,
            child: LayoutBuilder(builder: (context, constraints) {
              final width = constraints.maxWidth;
              return Stack(fit: StackFit.expand, children: [
                for (final i in visible)
                  Positioned(
                    key: ValueKey<int>(widget.meals[i]['id'] as int),
                    left: count == 1 ? 0 : width * .07,
                    right: count == 1 ? 0 : width * .07,
                    top: 6,
                    bottom: 8,
                    child: positionCard(
                      i - page,
                      width,
                      i == front,
                      cards.putIfAbsent(i, () {
                        final meal = Map<String, dynamic>.from(widget.meals[i]);
                        return MealCard(
                          api: widget.api,
                          meal: meal,
                          onEdit: () => widget.onEdit(meal),
                          onDelete: () => widget.onDelete(meal),
                        );
                      }),
                    ),
                  ),
              ]);
            }),
          );
        },
      ),
    );
    // Flutter can report a canceled pointer as the end of an accepted drag.
    return Listener(onPointerCancel: (_) => dragDistance = 0, child: deck);
  }

  Widget positionCard(double offset, double width, bool active, Widget card) {
    final depth = offset.abs().clamp(0.0, 1.0);
    final dx = offset * width * (.52 - .412 * depth);
    return Transform.translate(
      offset: Offset(dx, 0),
      child: Transform.scale(
        scale: 1 - .09 * depth,
        child: Opacity(
          opacity: (3 - offset.abs() * 2).clamp(0.0, 1.0),
          child: ExcludeFocus(
            excluding: !active,
            child: ExcludeSemantics(
              excluding: !active,
              child: IgnorePointer(
                ignoring: !active,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0x442f2419)
                            .withValues(alpha: .15 - .05 * depth),
                        blurRadius: 14 - 7 * depth,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(fit: StackFit.expand, children: [
                    card,
                    if (depth > 0)
                      IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: const Color(0xffdfd1bf)
                                .withValues(alpha: .94 * depth * depth),
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MealCard extends StatefulWidget {
  final Api api;
  final Map<String, dynamic> meal;
  final VoidCallback onEdit, onDelete;
  const MealCard(
      {super.key,
      required this.api,
      required this.meal,
      required this.onEdit,
      required this.onDelete});
  @override
  State<MealCard> createState() => _MealCardState();
}

class _MealCardState extends State<MealCard> {
  final ScrollController foodsScroll = ScrollController();
  @override
  void dispose() {
    foodsScroll.dispose();
    super.dispose();
  }

  Future<void> original() async {
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (context) => Scaffold(
                appBar: AppBar(title: const Text('本餐原照片')),
                body: LayoutBuilder(
                    builder: (context, c) => Center(
                        child: InteractiveViewer(
                            minScale: .7,
                            maxScale: 5,
                            child: PrivatePhoto(
                                api: widget.api,
                                path:
                                    '/analyses/${widget.meal['analysis_id']}/image',
                                size: math.min(c.maxWidth, c.maxHeight) - 24,
                                fallback: const Icon(
                                    Icons.broken_image_outlined,
                                    size: 40))))))));
  }

  Widget preview(String? analysisId) => LayoutBuilder(
        builder: (context, constraints) {
          final size =
              (constraints.biggest.shortestSide - 24).clamp(0.0, 122.0);
          if (analysisId != null) {
            return MealPhoto(
                api: widget.api, analysisId: analysisId, size: size);
          }
          return DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xffedddc5),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Center(
              child: FoodPresetImage(category: 'other', name: '', size: size),
            ),
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final m = widget.meal;
    final items = m['items'] as List;
    final analysisId = m['analysis_id'] as String?;
    final note = m['note'] as String? ?? '';
    final detail = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '食物明细 ↕',
          style: TextStyle(fontSize: 12, color: nutritionMuted),
        ),
        Expanded(
          child: Scrollbar(
            controller: foodsScroll,
            child: ListView.separated(
              key: PageStorageKey('foods-${m['id']}'),
              controller: foodsScroll,
              primary: false,
              padding: const EdgeInsets.only(right: 6),
              itemCount: items.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xffedf0eb)),
              itemBuilder: (_, i) => FoodTile(
                api: widget.api,
                food: Map<String, dynamic>.from(items[i]),
              ),
            ),
          ),
        ),
      ],
    );
    final actionStyle = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    );

    final source = analysisId != null
        ? TextButton(
            onPressed: original,
            style: actionStyle,
            child: const Text('查看原照片',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12)),
          )
        : const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text('手动或文字记录',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: nutritionMuted)),
          );

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final scale = MediaQuery.textScalerOf(context).scale(1);
              final compact = constraints.maxHeight < 255 * scale;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              m['meal_type'],
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${(m['total_calories'] as num).toStringAsFixed(0)} kcal',
                              style: const TextStyle(
                                color: accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (compact)
                        IconButton(
                          tooltip: '调整份量与营养',
                          icon: const Icon(Icons.tune, size: 18),
                          onPressed: widget.onEdit,
                        ),
                      PopupMenuButton<String>(
                        tooltip: '餐食操作',
                        onSelected: (v) =>
                            v == 'edit' ? widget.onEdit() : widget.onDelete(),
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'edit',
                            child: Text('编辑这餐'),
                          ),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('删除这餐'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Expanded(
                    child: compact
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: (constraints.maxWidth * .32).clamp(
                                  52.0,
                                  106.0,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: preview(analysisId)),
                                    source,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: detail),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                height: (constraints.maxHeight * .29).clamp(
                                  72.0,
                                  146.0,
                                ),
                                child: preview(analysisId),
                              ),
                              const SizedBox(height: 6),
                              Expanded(child: detail),
                            ],
                          ),
                  ),
                  if (note.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        note,
                        maxLines: compact ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: nutritionMuted,
                        ),
                      ),
                    ),
                  if (!compact)
                    Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: source,
                          ),
                        ),
                        Expanded(
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: TextButton(
                              onPressed: widget.onEdit,
                              style: actionStyle,
                              child: const Text(
                                '调整份量与营养',
                                textAlign: TextAlign.end,
                                style: TextStyle(fontSize: 12),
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
        ),
      ),
    );
  }
}
