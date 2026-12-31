import 'package:flutter/material.dart';
import 'package:what2eat/widgets/dish_description.dart';
import 'package:what2eat/widgets/hyphenated_text.dart';
import 'dart:io';
import 'dart:math';

import 'package:what2eat/models/dish.dart';
import 'package:what2eat/services/recipe_url_importer.dart';

class SwipePage extends StatelessWidget {
  final List<Dish> dishes;
  final int swipeIndex;

  final bool isSwipeCardFlipped;
  final double swipeVerticalOffset;
  final double swipeHorizontalOffset;
  final bool isRejecting;
  final bool isAnimatingHorizontal;
  final bool swipeLeftToSkip;

  final VoidCallback onReset;
  final Function({bool animate}) onRejectSwipe;
  final ValueChanged<Dish> onSaveSwipe;
  final VoidCallback onSkipLeftSwipe;
  final Future<void> Function(Dish) onScheduleDish;
  final VoidCallback onPreviousDish;
  final VoidCallback onFlipCard;
  final Function(double) onVerticalDragUpdate;
  final Function(DragEndDetails) onVerticalDragEnd;
  final VoidCallback onVerticalDragCancel;
  final ValueChanged<double> onHorizontalDragUpdate;
  final ValueChanged<DragEndDetails> onHorizontalDragEnd;
  final VoidCallback onHorizontalDragCancel;

  final List<String> allTags;
  final Set<String> activeTags;
  final ValueChanged<String> onTagToggled;

  const SwipePage({
    super.key,
    required this.dishes,
    required this.swipeIndex,
    required this.isSwipeCardFlipped,
    required this.swipeVerticalOffset,
    required this.swipeHorizontalOffset,
    required this.isRejecting,
    required this.isAnimatingHorizontal,
    required this.swipeLeftToSkip,
    required this.onReset,
    required this.onRejectSwipe,
    required this.onSaveSwipe,
    required this.onSkipLeftSwipe,
    required this.onScheduleDish,
    required this.onPreviousDish,
    required this.onFlipCard,
    required this.onVerticalDragUpdate,
    required this.onVerticalDragEnd,
    required this.onVerticalDragCancel,
    required this.onHorizontalDragUpdate,
    required this.onHorizontalDragEnd,
    required this.onHorizontalDragCancel,
    required this.allTags,
    required this.activeTags,
    required this.onTagToggled,
  });

  @override
  Widget build(BuildContext context) {
    return _buildSwipeTab(context);
  }

  Widget _buildSwipeStamp({
    required IconData icon,
    required Color color,
    required double opacity,
    required double angle,
  }) {
    if (opacity <= 0.01) return const SizedBox.shrink();
    return IgnorePointer(
      child: Opacity(
        opacity: opacity,
        child: Transform.rotate(
          angle: angle,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 4),
            ),
            child: Icon(icon, color: color, size: 48),
          ),
        ),
      ),
    );
  }

  Widget _buildSwipeCard(BuildContext context, Dish dish) {
    final verticalOffset = isRejecting
        ? swipeVerticalOffset // KEIN clamp bei Animation
        : swipeVerticalOffset.clamp(-220.0, 220.0);
    final horizontalOffset = isAnimatingHorizontal
        ? swipeHorizontalOffset
        : swipeHorizontalOffset.clamp(swipeLeftToSkip ? -240.0 : 0.0, 240.0);

    final rotationAngle = (horizontalOffset / 340.0).clamp(-0.35, 0.35);
    final saveProgress = (horizontalOffset / 110.0).clamp(0.0, 1.0);
    final skipLeftProgress = swipeLeftToSkip
        ? (-horizontalOffset / 110.0).clamp(0.0, 1.0)
        : 0.0;
    final skipUpProgress = (-verticalOffset / 110.0).clamp(0.0, 1.0);
    final skipProgress = max(skipLeftProgress, skipUpProgress);

    final isFlyingOut = isRejecting || isAnimatingHorizontal;
    final animationDuration = isFlyingOut
        ? const Duration(milliseconds: 220)
        : (horizontalOffset == 0 && verticalOffset == 0
              ? const Duration(milliseconds: 180)
              : const Duration(milliseconds: 40));

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 120),
            opacity: swipeVerticalOffset > 8 ? 1.0 : 0.0,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.blue.shade700,
                borderRadius: BorderRadius.circular(24),
              ),
              child: SafeArea(
                bottom: false,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(Icons.refresh, color: Colors.white, size: 34),
                        SizedBox(height: 8),
                        Text(
                          'Vorheriges Gericht',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        AnimatedContainer(
          duration: animationDuration,
          curve: Curves.easeOut,
          transformAlignment: Alignment.center,
          transform: Matrix4.translationValues(
            horizontalOffset,
            verticalOffset,
            0,
          )..rotateZ(rotationAngle),
          child: GestureDetector(
            onVerticalDragUpdate: (details) =>
                onVerticalDragUpdate(details.delta.dy),
            onVerticalDragEnd: (details) {
              if (swipeVerticalOffset < -50 ||
                  details.velocity.pixelsPerSecond.dy < -500) {
                // 🔺 nach oben → überspringen
                onRejectSwipe(animate: true);
              } else if (swipeVerticalOffset > 80 ||
                  details.velocity.pixelsPerSecond.dy > 500) {
                // 🔻 nach unten → vorheriges Gericht
                onPreviousDish();
              } else {
                // zurück in Mitte
                onVerticalDragEnd(details);
              }
            },
            onVerticalDragCancel: onVerticalDragCancel,
            onHorizontalDragUpdate: (details) =>
                onHorizontalDragUpdate(details.delta.dx),
            onHorizontalDragEnd: (details) {
              if (swipeHorizontalOffset > 80 ||
                  details.velocity.pixelsPerSecond.dx > 500) {
                // ➡️ nach rechts → merken & nächstes Gericht
                onSaveSwipe(dish);
              } else if (swipeLeftToSkip &&
                  (swipeHorizontalOffset < -80 ||
                      details.velocity.pixelsPerSecond.dx < -500)) {
                // ⬅️ nach links → überspringen (wenn aktiviert)
                onSkipLeftSwipe();
              } else {
                onHorizontalDragEnd(details);
              }
            },
            onHorizontalDragCancel: onHorizontalDragCancel,
            child: InkWell(
              onTap: onFlipCard,
              child: Card(
                elevation: 6,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                clipBehavior: Clip.hardEdge,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 300),
                      transitionBuilder: (child, animation) {
                        final rotate = Tween(
                          begin: 1.0,
                          end: 0.0,
                        ).animate(animation);
                        return AnimatedBuilder(
                          animation: rotate,
                          child: child,
                          builder: (context, child) {
                            final value = rotate.value;
                            return Transform(
                              transform: Matrix4.rotationY(value * 3.14159),
                              alignment: Alignment.center,
                              child: child,
                            );
                          },
                        );
                      },
                      child: isSwipeCardFlipped
                          ? _buildSwipeCardDetails(context, dish)
                          : _buildSwipeCardSummary(dish),
                    ),
                    if (saveProgress > 0.01)
                      IgnorePointer(
                        child: Container(
                          color: Colors.green.withValues(
                            alpha: 0.25 * saveProgress,
                          ),
                        ),
                      ),
                    if (skipProgress > 0.01)
                      IgnorePointer(
                        child: Container(
                          color: Colors.red.withValues(
                            alpha: 0.25 * skipProgress,
                          ),
                        ),
                      ),
                    Positioned(
                      top: 28,
                      left: 24,
                      child: _buildSwipeStamp(
                        icon: Icons.bookmark,
                        color: Colors.greenAccent.shade400,
                        opacity: saveProgress,
                        angle: -0.2,
                      ),
                    ),
                    Positioned(
                      top: 28,
                      right: 24,
                      child: _buildSwipeStamp(
                        icon: Icons.close,
                        color: Colors.redAccent.shade200,
                        opacity: skipProgress,
                        angle: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSwipeCardSummary(Dish dish) {
    return SizedBox.expand(
      key: const ValueKey('summary'),
      child: Stack(
        fit: StackFit.expand,
        children: [
          dish.localImagePath != null && File(dish.localImagePath!).existsSync()
              ? Image.file(File(dish.localImagePath!), fit: BoxFit.cover)
              : Image.network(
                  dish.imageUrl,
                  headers: RecipeUrlImporter.imageRequestHeaders,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: Colors.grey.shade300,
                    child: const Center(
                      child: Icon(Icons.broken_image, size: 60),
                    ),
                  ),
                ),
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Colors.black54],
              ),
            ),
          ),
          if (swipeIndex == 0)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 8,
                  horizontal: 12,
                ),
                decoration: BoxDecoration(
                  color: Colors.black45,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        swipeLeftToSkip
                            ? 'Tippe für Details. Rechts: Merken • Oben/Links: Überspringen • Unten: Zurück'
                            : 'Tippe für Details. Rechts: Merken • Oben: Überspringen • Unten: Zurück',
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 16,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: HyphenatedText(
                    dish.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${swipeIndex + 1}/${dishes.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSwipeCardDetails(BuildContext context, Dish dish) {
    return Container(
      key: const ValueKey('details'),
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          Expanded(
            flex: 2,
            child: Stack(
              fit: StackFit.expand,
              children: [
                dish.localImagePath != null &&
                        File(dish.localImagePath!).existsSync()
                    ? Image.file(File(dish.localImagePath!), fit: BoxFit.cover)
                    : Image.network(
                        dish.imageUrl,
                        headers: RecipeUrlImporter.imageRequestHeaders,
                        fit: BoxFit.cover,
                        errorBuilder: (context, error, stackTrace) => Container(
                          color: Colors.grey.shade300,
                          child: const Center(
                            child: Icon(Icons.broken_image, size: 60),
                          ),
                        ),
                      ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black54],
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: HyphenatedText(
                    dish.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 8,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                    child: SingleChildScrollView(
                      child: DishDescription(
                        description: dish.description,
                        style: const TextStyle(fontSize: 16),
                        emptyStyle: TextStyle(
                          fontSize: 16,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: FilledButton.tonalIcon(
                    onPressed: () => onScheduleDish(dish),
                    icon: const Icon(Icons.calendar_today_outlined, size: 18),
                    label: const Text('Einplanen'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTagFilterBar() {
    return SizedBox(
      height: 42,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          FilterChip(
            label: const Text('Alle'),
            selected: activeTags.isEmpty,
            onSelected: (_) => onTagToggled('__clear__'),
            showCheckmark: false,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          const SizedBox(width: 8),
          ...allTags.map((tag) {
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
                label: Text(tag),
                showCheckmark: false,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                selected: activeTags.contains(tag),
                onSelected: (_) => onTagToggled(tag),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSwipeTab(BuildContext context) {
    final showFilterBar =
        dishes.isNotEmpty || allTags.isNotEmpty || activeTags.isNotEmpty;

    Widget content;
    if (dishes.isEmpty) {
      content = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                activeTags.isNotEmpty
                    ? 'Keine Gerichte passen zu den ausgewählten Filtern.'
                    : 'Keine Gerichte zum Swipen. Füge zuerst ein Gericht hinzu.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (activeTags.isNotEmpty) ...[
                const SizedBox(height: 16),
                FilledButton.tonalIcon(
                  onPressed: () => onTagToggled('__clear__'),
                  icon: const Icon(Icons.filter_alt_off),
                  label: const Text('Filter zurücksetzen'),
                ),
              ],
            ],
          ),
        ),
      );
    } else if (swipeIndex >= dishes.length) {
      content = GestureDetector(
        onHorizontalDragEnd: (details) {
          if (details.velocity.pixelsPerSecond.dx < -200) {
            onReset();
          }
        },
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Ende des Stapels erreicht.',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Wische nach links, um den Stapel zurückzusetzen.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.refresh),
                label: const Text('Zurücksetzen'),
              ),
            ],
          ),
        ),
      );
    } else {
      content = Stack(
        alignment: Alignment.center,
        children: [
                // 🔹 Hintergrundkarten
                for (
                  int level = min(
                    dishes.length,
                    dishes.length - swipeIndex - 1,
                  );
                  level >= 1;
                  level--
                )
                  Positioned(
                    top: 16.0 * level,
                    left: 16.0 * level,
                    right: 16.0 * level,
                    bottom: 16.0 * level,
                    child: Card(
                      clipBehavior: Clip.hardEdge,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          dishes[swipeIndex + level].localImagePath != null &&
                                  File(
                                    dishes[swipeIndex + level].localImagePath!,
                                  ).existsSync()
                              ? Image.file(
                                  File(
                                    dishes[swipeIndex + level].localImagePath!,
                                  ),
                                  fit: BoxFit.cover,
                                )
                              : Image.network(
                                  dishes[swipeIndex + level].imageUrl,
                                  headers:
                                      RecipeUrlImporter.imageRequestHeaders,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                    color: Colors.grey.shade300,
                                    child: const Center(
                                      child: Icon(Icons.broken_image, size: 60),
                                    ),
                                  ),
                                ),
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Colors.transparent, Colors.black54],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                // 🔥 FEHLT BEI DIR
                Positioned(
                  top: 16,
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: _buildSwipeCard(context, dishes[swipeIndex]),
                ),
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 5, bottom: 0),
      child: Column(
        children: [
          if (showFilterBar) _buildTagFilterBar(),
          Expanded(child: content),
          if (dishes.isNotEmpty && swipeIndex < dishes.length)
            const SizedBox(height: 32),
        ],
      ),
    );
  }
}
