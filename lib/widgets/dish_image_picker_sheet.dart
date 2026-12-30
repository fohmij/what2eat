import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:photo_manager_image_provider/photo_manager_image_provider.dart';

enum DishImagePickerAction { file, camera, scanRecipe, systemGallery }

class DishImagePickerResult {
  const DishImagePickerResult._({required this.action, this.filePath});

  const DishImagePickerResult.file(String path)
    : this._(action: DishImagePickerAction.file, filePath: path);

  const DishImagePickerResult.camera()
    : this._(action: DishImagePickerAction.camera);

  const DishImagePickerResult.scanRecipe()
    : this._(action: DishImagePickerAction.scanRecipe);

  const DishImagePickerResult.systemGallery()
    : this._(action: DishImagePickerAction.systemGallery);

  final DishImagePickerAction action;
  final String? filePath;
}

Future<DishImagePickerResult?> showDishImagePickerSheet(
  BuildContext context, {
  String title = 'Bild hinzufügen',
  bool showScanRecipeOption = true,
  bool autoLoadGallery = true,
}) {
  return showModalBottomSheet<DishImagePickerResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (_) => DishImagePickerSheet(
      title: title,
      showScanRecipeOption: showScanRecipeOption,
      autoLoadGallery: autoLoadGallery,
    ),
  );
}

class DishImagePickerSheet extends StatefulWidget {
  const DishImagePickerSheet({
    super.key,
    this.title = 'Bild hinzufügen',
    this.showScanRecipeOption = true,
    this.autoLoadGallery = true,
  });

  final String title;
  final bool showScanRecipeOption;
  final bool autoLoadGallery;

  @override
  State<DishImagePickerSheet> createState() => _DishImagePickerSheetState();
}

class _DishImagePickerSheetState extends State<DishImagePickerSheet>
    with WidgetsBindingObserver {
  static const int _galleryPageSize = 80;

  final List<AssetEntity> _galleryImages = [];
  AssetPathEntity? _galleryAlbum;
  int _galleryPage = 0;
  bool _galleryLoading = true;
  bool _galleryLoadingMore = false;
  bool _galleryHasMore = true;
  bool _galleryPermissionGranted = false;
  bool _galleryLimitedAccess = false;
  String? _galleryError;
  String? _selectingAssetId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.autoLoadGallery) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadGallery();
      });
    } else {
      _galleryLoading = false;
      _galleryHasMore = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (widget.autoLoadGallery &&
        state == AppLifecycleState.resumed &&
        !_galleryLoading &&
        _selectingAssetId == null) {
      _loadGallery(requestPermission: false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _loadGallery({bool requestPermission = true}) async {
    if (!mounted) return;
    setState(() {
      _galleryLoading = true;
      _galleryError = null;
      _galleryImages.clear();
      _galleryAlbum = null;
      _galleryPage = 0;
      _galleryHasMore = true;
      _galleryPermissionGranted = false;
      _galleryLimitedAccess = false;
    });

    const requestOption = PermissionRequestOption(
      androidPermission: AndroidPermission(
        type: RequestType.image,
        mediaLocation: false,
      ),
    );

    try {
      final permission = requestPermission
          ? await PhotoManager.requestPermissionExtend(
              requestOption: requestOption,
            )
          : await PhotoManager.getPermissionState(requestOption: requestOption);
      if (!mounted) return;

      if (!permission.hasAccess) {
        setState(() {
          _galleryLoading = false;
          _galleryError =
              'Für die direkte Galerie-Vorschau braucht What2Eat Zugriff auf deine Fotos.';
        });
        return;
      }

      final albums = await PhotoManager.getAssetPathList(
        onlyAll: true,
        type: RequestType.image,
        filterOption: FilterOptionGroup(
          orders: [OrderOption(type: OrderOptionType.createDate, asc: false)],
        ),
      );
      if (!mounted) return;

      setState(() {
        _galleryPermissionGranted = true;
        _galleryLimitedAccess = permission.isLimited;
        _galleryAlbum = albums.isEmpty ? null : albums.first;
        if (albums.isEmpty) {
          _galleryLoading = false;
          _galleryHasMore = false;
        }
      });

      if (albums.isNotEmpty) {
        await _loadMoreGallery();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galleryLoading = false;
        _galleryHasMore = false;
        _galleryError = 'Galerie konnte nicht geladen werden.';
      });
    }
  }

  Future<void> _loadMoreGallery() async {
    final album = _galleryAlbum;
    if (album == null || _galleryLoadingMore || !_galleryHasMore) return;

    setState(() => _galleryLoadingMore = true);
    try {
      final images = await album.getAssetListPaged(
        page: _galleryPage,
        size: _galleryPageSize,
      );
      if (!mounted) return;
      setState(() {
        _galleryImages.addAll(images);
        _galleryPage++;
        _galleryHasMore = images.length == _galleryPageSize;
        _galleryLoading = false;
        _galleryLoadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galleryLoadingMore = false;
        _galleryLoading = false;
        _galleryHasMore = false;
        _galleryError = 'Weitere Bilder konnten nicht geladen werden.';
      });
    }
  }

  Future<void> _chooseMoreLimitedPhotos() async {
    try {
      await PhotoManager.presentLimited(type: RequestType.image);
      if (mounted) {
        await _loadGallery(requestPermission: false);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _galleryError = 'Fotoauswahl konnte nicht geöffnet werden.';
      });
    }
  }

  Future<void> _selectAsset(AssetEntity asset) async {
    if (_selectingAssetId != null) return;
    setState(() => _selectingAssetId = asset.id);
    try {
      final file = await asset.file;
      if (!mounted) return;
      if (file == null) {
        setState(() {
          _selectingAssetId = null;
          _galleryError = 'Ausgewähltes Bild konnte nicht geladen werden.';
        });
        return;
      }
      Navigator.of(context).pop(DishImagePickerResult.file(file.path));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _selectingAssetId = null;
        _galleryError = 'Ausgewähltes Bild konnte nicht geladen werden.';
      });
    }
  }

  Widget _buildQuickActionTile({
    required BuildContext context,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final tileColor = isDark
        ? const Color(0xFF252532)
        : const Color(0xFFF3F5F7);
    final borderColor = isDark
        ? const Color(0xFF363646)
        : const Color(0xFFE2E6EA);

    return Expanded(
      child: Material(
        color: tileColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderColor),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: _selectingAssetId == null ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(
                      alpha: isDark ? 0.22 : 0.14,
                    ),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 19, color: colors.primary),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final mutedTextColor = isDark
        ? const Color(0xFFA8A8B8)
        : const Color(0xFF666B73);

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (sheetContext, scrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: colors.surface,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 6),
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.onSurfaceVariant.withAlpha(120),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Schließen',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: NotificationListener<ScrollNotification>(
                    onNotification: (notification) {
                      if (notification.metrics.extentAfter < 400 &&
                          !_galleryLoading &&
                          !_galleryLoadingMore &&
                          _galleryHasMore) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _loadMoreGallery();
                        });
                      }
                      return false;
                    },
                    child: CustomScrollView(
                      controller: scrollController,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    _buildQuickActionTile(
                                      context: context,
                                      icon: Icons.camera_alt_outlined,
                                      label: 'Foto aufnehmen',
                                      onTap: () => Navigator.of(
                                        context,
                                      ).pop(const DishImagePickerResult.camera()),
                                    ),
                                    if (widget.showScanRecipeOption) ...[
                                      const SizedBox(width: 10),
                                      _buildQuickActionTile(
                                        context: context,
                                        icon: Icons.document_scanner_outlined,
                                        label: 'Rezept scannen',
                                        onTap: () => Navigator.of(context).pop(
                                          const DishImagePickerResult.scanRecipe(),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Text(
                                      'Galerie',
                                      style: theme.textTheme.labelLarge?.copyWith(
                                        fontWeight: FontWeight.w700,
                                        color: mutedTextColor,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const Expanded(child: Divider(height: 1)),
                                    if (_galleryLimitedAccess) ...[
                                      const SizedBox(width: 8),
                                      TextButton(
                                        onPressed: _chooseMoreLimitedPhotos,
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                        ),
                                        child: const Text('Mehr freigeben'),
                                      ),
                                    ],
                                  ],
                                ),
                                if (_galleryError != null) ...[
                                  const SizedBox(height: 12),
                                  Text(
                                    _galleryError!,
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: mutedTextColor,
                                    ),
                                  ),
                                ],
                                if (!_galleryPermissionGranted &&
                                    !_galleryLoading) ...[
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: PhotoManager.openSetting,
                                    icon: const Icon(Icons.settings_outlined),
                                    label: const Text(
                                      'Galeriezugriff in Einstellungen erlauben',
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: () => Navigator.of(context).pop(
                                      const DishImagePickerResult.systemGallery(),
                                    ),
                                    icon: const Icon(
                                      Icons.photo_library_outlined,
                                    ),
                                    label: const Text('System-Galerie öffnen'),
                                  ),
                                ],
                                if (_galleryPermissionGranted &&
                                    !_galleryLoading &&
                                    _galleryImages.isEmpty) ...[
                                  const SizedBox(height: 24),
                                  Text(
                                    'Keine Bilder in der Galerie gefunden.',
                                    textAlign: TextAlign.center,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: mutedTextColor,
                                    ),
                                  ),
                                  if (_galleryLimitedAccess) ...[
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: _chooseMoreLimitedPhotos,
                                      child: const Text(
                                        'Weitere Fotos freigeben',
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                        ),
                        if (_galleryImages.isNotEmpty)
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            sliver: SliverGrid(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final asset = _galleryImages[index];
                                  final isSelecting =
                                      _selectingAssetId == asset.id;
                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => _selectAsset(asset),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: Stack(
                                          fit: StackFit.expand,
                                          children: [
                                            AssetEntityImage(
                                              asset,
                                              isOriginal: false,
                                              thumbnailSize:
                                                  const ThumbnailSize.square(
                                                    250,
                                                  ),
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Container(
                                                    color: isDark
                                                        ? const Color(
                                                            0xFF252532,
                                                          )
                                                        : const Color(
                                                            0xFFECEEF1,
                                                          ),
                                                    child: const Center(
                                                      child: Icon(
                                                        Icons
                                                            .broken_image_outlined,
                                                      ),
                                                    ),
                                                  ),
                                            ),
                                            if (isSelecting)
                                              Container(
                                                color: Colors.black.withValues(
                                                  alpha: 0.45,
                                                ),
                                                child: const Center(
                                                  child: SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2.2,
                                                          color: Colors.white,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                childCount: _galleryImages.length,
                              ),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 4,
                                    mainAxisSpacing: 6,
                                    crossAxisSpacing: 6,
                                    childAspectRatio: 1,
                                  ),
                            ),
                          ),
                        if (_galleryLoading || _galleryLoadingMore)
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                          ),
                        const SliverToBoxAdapter(child: SizedBox(height: 24)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
