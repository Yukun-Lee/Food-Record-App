import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:material_ui/material_ui.dart';

import 'api.dart';
import 'nutrition_ui.dart';

class MealCarousel extends StatefulWidget {
  final Api api;
  final List<dynamic> meals;
  final int? selectedId;
  final ValueChanged<Map<String, dynamic>> onEdit, onDelete;

  const MealCarousel({
    super.key,
    required this.api,
    required this.meals,
    required this.onEdit,
    required this.onDelete,
    this.selectedId,
  });

  @override
  State<MealCarousel> createState() => _MealCarouselState();
}

class _MealCarouselState extends State<MealCarousel> {
  final thumbnails = ScrollController(keepScrollOffset: false);
  int index = 0;
  double dragDistance = 0;
  (int, double, double)? thumbnailLayout;

  @override
  void initState() {
    super.initState();
    index = math.max(
      0,
      widget.meals.indexWhere((meal) => meal['id'] == widget.selectedId),
    );
  }

  @override
  void didUpdateWidget(covariant MealCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.meals.isEmpty) {
      index = 0;
      return;
    }
    final previousId = oldWidget.meals.isEmpty
        ? null
        : oldWidget.meals[index]['id'];
    final selectedId = widget.selectedId != oldWidget.selectedId
        ? widget.selectedId
        : previousId;
    final next = widget.meals.indexWhere((meal) => meal['id'] == selectedId);
    index = next < 0 ? math.min(index, widget.meals.length - 1) : next;
  }

  @override
  void dispose() {
    thumbnails.dispose();
    super.dispose();
  }

  void select(int next) {
    if (next == index) return;
    setState(() => index = next);
  }

  void turnPage(int direction) =>
      select((index + direction).clamp(0, widget.meals.length - 1));

  void finishSwipe(DragEndDetails details) {
    final distance = dragDistance;
    dragDistance = 0;
    final velocity = details.primaryVelocity ?? 0;
    final flick =
        distance.abs() >= 18 &&
        velocity.abs() >= 550 &&
        velocity.sign == distance.sign;
    if (distance.abs() >= 44 || flick) {
      turnPage(distance < 0 ? 1 : -1);
    }
  }

  void revealSelectedThumbnail(
    double tileWidth,
    double gap,
    double viewportWidth,
  ) {
    final layout = (index, tileWidth + gap, viewportWidth);
    if (thumbnailLayout == layout) return;
    thumbnailLayout = layout;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || thumbnailLayout != layout || !thumbnails.hasClients) {
        return;
      }
      final position = thumbnails.position;
      if (!position.hasContentDimensions) return;
      final start = index * (tileWidth + gap);
      final end = start + tileWidth;
      final visibleStart = position.pixels;
      final offset = visibleStart
          .clamp(math.min(start, end - position.viewportDimension), start)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((offset - visibleStart).abs() > .5) {
        position.jumpTo(offset.toDouble());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.meals.length;
    if (count == 0) return const SizedBox.shrink();
    final meal = Map<String, dynamic>.from(widget.meals[index]);
    final canSwitch = count > 1;
    if (!canSwitch) thumbnailLayout = null;
    final card = Listener(
      onPointerCancel: (_) => dragDistance = 0,
      child: GestureDetector(
        key: const ValueKey('meal-deck-swipe'),
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: canSwitch ? (_) => dragDistance = 0 : null,
        onHorizontalDragUpdate: canSwitch
            ? (details) => dragDistance += details.primaryDelta ?? 0
            : null,
        onHorizontalDragEnd: canSwitch ? finishSwipe : null,
        child: Semantics(
          label: '当前餐食',
          onIncrease: index < count - 1 ? () => turnPage(1) : null,
          onDecrease: index > 0 ? () => turnPage(-1) : null,
          child: DecoratedBox(
            key: ValueKey<int>(meal['id'] as int),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x182f2419),
                  blurRadius: 14,
                  offset: Offset(0, 5),
                ),
              ],
            ),
            child: MealCard(
              api: widget.api,
              meal: meal,
              onEdit: () => widget.onEdit(meal),
              onDelete: () => widget.onDelete(meal),
            ),
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 430;
        final short = constraints.maxHeight < 262;
        final thumbnailHeight = compact ? (short ? 50.0 : 77.0) : 66.0;
        final gap = compact ? 7.0 : 10.0;
        final tileWidth = math.max(
          (constraints.maxWidth - gap * 3) / 4,
          compact ? 66.0 : 110.0,
        );
        final occupiedWidth = count * tileWidth + (count - 1) * gap;
        final overflows = occupiedWidth > constraints.maxWidth + .5;
        final centeredInset = overflows
            ? 0.0
            : math.max(0.0, (constraints.maxWidth - occupiedWidth) / 2);
        if (canSwitch && overflows) {
          revealSelectedThumbnail(tileWidth, gap, constraints.maxWidth);
        } else {
          thumbnailLayout = null;
        }
        final showScrollbar = !compact && overflows;
        final scrollBehavior = ScrollConfiguration.of(context);

        return Padding(
          padding: EdgeInsets.only(top: short ? 5 : 8, bottom: short ? 2 : 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SizedBox(
                  height: constraints.maxWidth >= 406 ? 356 : 310,
                  child: card,
                ),
              ),
              if (canSwitch) ...[
                SizedBox(height: short ? 5 : 12),
                SizedBox(
                  height: thumbnailHeight + (showScrollbar ? 7 : 0),
                  child: Scrollbar(
                    controller: thumbnails,
                    thumbVisibility: showScrollbar,
                    thickness: 4,
                    child: Padding(
                      padding: EdgeInsets.only(bottom: showScrollbar ? 7 : 0),
                      child: ScrollConfiguration(
                        behavior: scrollBehavior.copyWith(
                          scrollbars: false,
                          dragDevices: {
                            ...scrollBehavior.dragDevices,
                            PointerDeviceKind.mouse,
                          },
                        ),
                        child: ListView.separated(
                          key: const ValueKey('meal-thumbnail-strip'),
                          controller: thumbnails,
                          primary: false,
                          padding: EdgeInsets.symmetric(
                            horizontal: centeredInset,
                          ),
                          physics: overflows
                              ? null
                              : const NeverScrollableScrollPhysics(),
                          scrollDirection: Axis.horizontal,
                          itemCount: count,
                          separatorBuilder: (_, __) => SizedBox(width: gap),
                          itemBuilder: (context, itemIndex) {
                            final thumbnail = Map<String, dynamic>.from(
                              widget.meals[itemIndex],
                            );
                            return SizedBox(
                              width: tileWidth,
                              child: _MealThumbnail(
                                api: widget.api,
                                meal: thumbnail,
                                compact: compact,
                                imageSize: compact ? (short ? 22 : 33) : 40,
                                selected: index == itemIndex,
                                onTap: () => select(itemIndex),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MealThumbnail extends StatelessWidget {
  final Api api;
  final Map<String, dynamic> meal;
  final bool compact, selected;
  final double imageSize;
  final VoidCallback onTap;

  const _MealThumbnail({
    required this.api,
    required this.meal,
    required this.compact,
    required this.imageSize,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final analysisId = meal['analysis_id'] as String?;
    final items = meal['items'] as List? ?? const [];
    final firstFood = items.isEmpty ? null : items.first as Map;
    final fallback = FoodPresetImage(
      category: firstFood?['category'] as String? ?? 'other',
      name: firstFood?['name'] as String? ?? '',
      size: imageSize - 4,
    );
    final photo = SizedBox.square(
      dimension: imageSize,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xffeee0ca),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Center(
          child: analysisId == null
              ? fallback
              : PrivatePhoto(
                  api: api,
                  path: '/analyses/$analysisId/sticker',
                  size: imageSize - 5,
                  fallback: fallback,
                ),
        ),
      ),
    );
    final caption = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: compact
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Text(
          meal['meal_type'] as String,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 12 : 14,
            height: 1.2,
            fontWeight: FontWeight.w700,
            color: selected ? const Color(0xff24543f) : ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${(meal['total_calories'] as num).toStringAsFixed(0)} kcal',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compact ? 10 : 12,
            height: 1.2,
            color: nutritionMuted,
          ),
        ),
      ],
    );

    return Semantics(
      key: ValueKey('meal-thumbnail-${meal['id']}'),
      button: true,
      selected: selected,
      child: Material(
        color: selected ? const Color(0xffedf4eb) : const Color(0xfffffefa),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(compact ? 12 : 15),
          side: BorderSide(
            width: selected ? 1.4 : 1,
            color: selected ? const Color(0xff408266) : const Color(0xffe8e2d6),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: compact
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    photo,
                    const SizedBox(height: 4),
                    Flexible(
                      child: FittedBox(fit: BoxFit.scaleDown, child: caption),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  child: Row(
                    children: [
                      photo,
                      const SizedBox(width: 9),
                      Expanded(child: caption),
                    ],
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
  const MealCard({
    super.key,
    required this.api,
    required this.meal,
    required this.onEdit,
    required this.onDelete,
  });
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
                  path: '/analyses/${widget.meal['analysis_id']}/image',
                  size: math.min(c.maxWidth, c.maxHeight) - 24,
                  fallback: const Icon(Icons.broken_image_outlined, size: 40),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget preview(String? analysisId) => LayoutBuilder(
    builder: (context, constraints) {
      const inset = 9.0;
      final size = (constraints.biggest.shortestSide - 2 * inset).clamp(
        0.0,
        216.0,
      );
      if (analysisId != null) {
        return MealPhoto(
          api: widget.api,
          analysisId: analysisId,
          size: size,
          inset: inset,
        );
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
    final actionStyle = TextButton.styleFrom(
      visualDensity: VisualDensity.compact,
      minimumSize: const Size(0, 38),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: ColoredBox(
        color: const Color(0xfffffefa),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(13, 1, 13, 0),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final wide = width >= 380;
              final imageWidth = wide
                  ? (width * .43).clamp(160.0, 242.0)
                  : (width * .32).clamp(55.0, 120.0);
              final inlineFood =
                  !wide || MediaQuery.textScalerOf(context).scale(1) > 1.3;

              return Column(
                mainAxisSize: MainAxisSize.min,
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
                                color: ink,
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
                      PopupMenuButton<String>(
                        tooltip: '餐食操作',
                        icon: const Icon(Icons.more_horiz, size: 20),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(40, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          padding: EdgeInsets.zero,
                        ),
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
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: imageWidth,
                          key: ValueKey('meal-preview-${m['id']}'),
                          child: wide
                              ? preview(analysisId)
                              : Align(
                                  alignment: Alignment.topCenter,
                                  child: SizedBox(
                                    width: imageWidth,
                                    height: imageWidth * 1.38,
                                    child: preview(analysisId),
                                  ),
                                ),
                        ),
                        SizedBox(width: wide ? 17 : 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                '食物明细',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: nutritionMuted,
                                ),
                              ),
                              Expanded(
                                child: LayoutBuilder(
                                  builder: (context, viewport) {
                                    // Fill the visible list with three standard rows.
                                    // Longer rows can grow and remain readable by scrolling.
                                    final rowHeight = math.max(
                                      0.0,
                                      (viewport.maxHeight - 2) / 3,
                                    );
                                    return Scrollbar(
                                      controller: foodsScroll,
                                      child: ListView.separated(
                                        key: PageStorageKey('foods-${m['id']}'),
                                        controller: foodsScroll,
                                        primary: false,
                                        padding: const EdgeInsets.only(
                                          right: 4,
                                        ),
                                        itemCount:
                                            items.length +
                                            (note.isEmpty ? 0 : 1),
                                        separatorBuilder: (_, __) =>
                                            const Divider(
                                              height: 1,
                                              color: Color(0xffe8e8e0),
                                            ),
                                        itemBuilder: (_, i) {
                                          if (i == items.length) {
                                            return Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 6,
                                                  ),
                                              child: Text(
                                                note,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: nutritionMuted,
                                                ),
                                              ),
                                            );
                                          }
                                          return Container(
                                            constraints: BoxConstraints(
                                              minHeight: rowHeight,
                                            ),
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: FoodTile(
                                              food: Map<String, dynamic>.from(
                                                items[i],
                                              ),
                                              compact: inlineFood,
                                            ),
                                          );
                                        },
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: wide ? 9 : 3),
                  const Divider(height: 1, color: Color(0xffe8e8e0)),
                  Row(
                    children: [
                      Expanded(
                        child: Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: analysisId != null
                              ? TextButton(
                                  onPressed: original,
                                  style: actionStyle,
                                  child: const Text(
                                    '查看原照片',
                                    style: TextStyle(fontSize: 12),
                                  ),
                                )
                              : const Text(
                                  '手动或文字记录',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: nutritionMuted,
                                  ),
                                ),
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
