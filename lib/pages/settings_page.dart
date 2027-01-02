import 'package:flutter/material.dart';
import 'package:what2eat/models/skip_swipe_direction.dart';

class SettingsPage extends StatelessWidget {
  final VoidCallback onBackup;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;
  final SkipSwipeDirection skipSwipeDirection;
  final ValueChanged<SkipSwipeDirection> onSkipSwipeDirectionChanged;
  final bool cacheUrlImagesOffline;
  final ValueChanged<bool>? onCacheUrlImagesOfflineChanged;
  final int uncachedUrlImageCount;
  final bool isCachingUrlImages;
  final VoidCallback? onCacheExistingUrlImages;
  final int dishCount;
  final int swipeIndex;
  final bool hasMoreCards;

  const SettingsPage({
    super.key,
    required this.onBackup,
    required this.themeMode,
    required this.onThemeModeChanged,
    required this.skipSwipeDirection,
    required this.onSkipSwipeDirectionChanged,
    this.cacheUrlImagesOffline = true,
    this.onCacheUrlImagesOfflineChanged,
    this.uncachedUrlImageCount = 0,
    this.isCachingUrlImages = false,
    this.onCacheExistingUrlImages,
    required this.dishCount,
    required this.swipeIndex,
    required this.hasMoreCards,
  });

  @override
  Widget build(BuildContext context) {
    return _buildSettingsTab(context);
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 10),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: isDark ? const Color(0xFF9A9AA8) : const Color(0xFF666670),
        ),
      ),
    );
  }

  Widget _buildSectionCard(BuildContext context, List<Widget> children) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.07);

    final spacedChildren = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      if (i > 0) {
        spacedChildren.add(
          Divider(
            height: 1,
            thickness: 0.8,
            indent: 16,
            endIndent: 16,
            color: dividerColor,
          ),
        );
      }
      spacedChildren.add(children[i]);
    }

    return Material(
      color: isDark ? const Color(0xFF252532) : const Color(0xFFF3F4F6),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: spacedChildren,
      ),
    );
  }

  Widget _buildSettingsTab(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtitleColor =
        isDark ? const Color(0xFF9A9AA8) : const Color(0xFF666670);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _buildSectionHeader(context, 'Allgemein'),
        _buildSectionCard(context, [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.dark_mode_outlined),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theme',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Darstellung der App festlegen',
                        style: TextStyle(fontSize: 13, color: subtitleColor),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                PopupMenuButton<ThemeMode>(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isDark
                          ? const Color.fromARGB(255, 74, 74, 74)
                          : const Color.fromARGB(255, 200, 200, 200),
                      width: 1,
                    ),
                  ),
                  initialValue: themeMode,
                  onSelected: onThemeModeChanged,
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      padding: const EdgeInsets.only(left: 12),
                      value: ThemeMode.system,
                      child: Row(
                        children: [
                          if (themeMode == ThemeMode.system)
                            const Icon(Icons.check, size: 20)
                          else
                            const SizedBox(width: 20),
                          const SizedBox(width: 12),
                          const Text('System'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: ThemeMode.light,
                      child: Row(
                        children: [
                          if (themeMode == ThemeMode.light)
                            const Icon(Icons.check, size: 20)
                          else
                            const SizedBox(width: 20),
                          const SizedBox(width: 12),
                          const Text('Hell'),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: ThemeMode.dark,
                      child: Row(
                        children: [
                          if (themeMode == ThemeMode.dark)
                            const Icon(Icons.check, size: 20)
                          else
                            const SizedBox(width: 20),
                          const SizedBox(width: 12),
                          const Text('Dunkel'),
                        ],
                      ),
                    ),
                  ],
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E1E2A)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.black.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            themeMode == ThemeMode.system
                                ? 'System'
                                : themeMode == ThemeMode.light
                                ? 'Hell'
                                : 'Dunkel',
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_drop_down, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Icon(Icons.swipe_outlined),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Überspringen beim Swipen',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Richtung zum Überspringen von Gerichten',
                        style: TextStyle(fontSize: 13, color: subtitleColor),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                PopupMenuButton<SkipSwipeDirection>(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isDark
                          ? const Color.fromARGB(255, 74, 74, 74)
                          : const Color.fromARGB(255, 200, 200, 200),
                      width: 1,
                    ),
                  ),
                  initialValue: skipSwipeDirection,
                  onSelected: onSkipSwipeDirectionChanged,
                  itemBuilder: (context) => SkipSwipeDirection.values.map((
                    direction,
                  ) {
                    return PopupMenuItem<SkipSwipeDirection>(
                      value: direction,
                      child: Row(
                        children: [
                          if (skipSwipeDirection == direction)
                            const Icon(Icons.check, size: 20)
                          else
                            const SizedBox(width: 20),
                          const SizedBox(width: 12),
                          Text(direction.label),
                        ],
                      ),
                    );
                  }).toList(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E1E2A)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.14)
                            : Colors.black.withValues(alpha: 0.14),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(skipSwipeDirection.label),
                          const SizedBox(width: 6),
                          const Icon(Icons.arrow_drop_down, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            secondary: const Icon(Icons.download_for_offline_outlined),
            title: const Text(
              'URL-Bilder offline speichern',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Speichert Bilder aus Bild-URLs und Rezept-Importen lokal in der App, damit sie auch offline verfügbar sind',
              style: TextStyle(fontSize: 13, color: subtitleColor),
            ),
            value: cacheUrlImagesOffline,
            onChanged: onCacheUrlImagesOfflineChanged,
          ),
          if (cacheUrlImagesOffline &&
              uncachedUrlImageCount > 0 &&
              onCacheExistingUrlImages != null)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 6,
              ),
              leading: isCachingUrlImages
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  : const Icon(Icons.downloading_outlined),
              title: Text(
                isCachingUrlImages
                    ? 'Bilder werden heruntergeladen...'
                    : 'Bestehende URL-Bilder herunterladen',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '$uncachedUrlImageCount ${uncachedUrlImageCount == 1 ? 'Bild' : 'Bilder'} noch nicht offline gespeichert',
                style: TextStyle(fontSize: 13, color: subtitleColor),
              ),
              trailing: isCachingUrlImages
                  ? null
                  : const Icon(Icons.chevron_right),
              onTap: isCachingUrlImages ? null : onCacheExistingUrlImages,
            ),
        ]),
        const SizedBox(height: 24),
        _buildSectionHeader(context, 'Backup'),
        _buildSectionCard(context, [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text(
              'Externes Backup',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              'Gerichte sichern oder wiederherstellen',
              style: TextStyle(fontSize: 13, color: subtitleColor),
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: onBackup,
          ),
        ]),
        const SizedBox(height: 24),
        _buildSectionHeader(context, 'Übersicht'),
        _buildSectionCard(context, [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: const Icon(Icons.info_outline),
            title: const Text(
              'Gerichte insgesamt',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '$dishCount Gerichte gespeichert',
              style: TextStyle(fontSize: 13, color: subtitleColor),
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 6,
            ),
            leading: const Icon(Icons.shuffle),
            title: const Text(
              'Swipe Fortschritt',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              hasMoreCards
                  ? 'Aktuelles Gericht ${swipeIndex + 1} von $dishCount'
                  : 'Stapel vollständig geswiped',
              style: TextStyle(fontSize: 13, color: subtitleColor),
            ),
          ),
        ]),
      ],
    );
  }
}
