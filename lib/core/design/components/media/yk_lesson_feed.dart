
import 'package:flutter/material.dart' hide Text;
import 'package:yeki/core/i18n/texte.dart';

import '../../tokens/tokens.dart';

class YkLessonFeedItem {
  const YkLessonFeedItem({
    required this.id,
    required this.player,
    this.isLiked = false,
    this.isFavorite = false,
    this.likeCount = 0,
    this.favoriteCount = 0,
  });

  final String id;

  /// Le contenu de la « page » (vidéo, PDF, texte riche…) — fourni par
  /// l'appelant, ce composant ne sait rien du type de média.
  final Widget player;
  final bool isLiked;
  final bool isFavorite;

  /// Compteurs affichés sous les boutons (0 = libellé seul).
  final int likeCount;
  final int favoriteCount;
}

/// Flux vertical immersif « style TikTok à la Yéki » — CDC_DESIGN §5.3.5,
/// pour `detail_lecon_page.dart` (aujourd'hui une page scrollable
/// classique, sans rapport — composant entièrement nouveau, écran non
/// migré dans ce ticket).
///
/// Toutes les actions sont des callbacks : ce composant ne fait aucun
/// appel réseau (like/favori/téléchargement/partage restent la
/// responsabilité de l'écran appelant).
class YkLessonFeed extends StatefulWidget {
  const YkLessonFeed({
    super.key,
    required this.items,
    this.onLike,
    this.onFavorite,
    this.onPreoccupation,
    required this.onDownload,
    this.onSupplements,
    this.onPageChanged,
    this.initialIndex = 0,
    this.habillageVisible = true,
  });

  /// `false` : barres de progression et boutons d'action masqués (tap sur
  /// la vidéo, géré par l'appelant) — seule la vidéo reste visible.
  final bool habillageVisible;

  final List<YkLessonFeedItem> items;
  /// `null` (aimer, favori, préoccupation) masque le bouton.
  final ValueChanged<String>? onLike;
  final ValueChanged<String>? onFavorite;
  final ValueChanged<String>? onPreoccupation;
  final ValueChanged<String> onDownload;
  final ValueChanged<String>? onSupplements;
  final ValueChanged<int>? onPageChanged;

  /// Page affichée à l'ouverture — l'appelant connaît déjà la leçon
  /// exacte demandée (ex. clic sur une leçon précise dans le sommaire du
  /// cours) ; `0` par défaut (comportement inchangé pour tout appelant
  /// qui n'a pas de leçon précise à cibler).
  final int initialIndex;

  @override
  State<YkLessonFeed> createState() => _YkLessonFeedState();
}

class _YkLessonFeedState extends State<YkLessonFeed> {
  late final PageController _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.items[_index];

    return Stack(
      children: [
        PageView.builder(
          controller: _controller,
          scrollDirection: Axis.vertical,
          itemCount: widget.items.length,
          onPageChanged: (i) {
            setState(() => _index = i);
            widget.onPageChanged?.call(i);
          },
          itemBuilder: (context, i) => widget.items[i].player,
        ),
        Positioned(
          top: YkSpacing.sm,
          left: YkSpacing.md,
          right: YkSpacing.md,
          child: _masquable(Row(
            children: [
              for (var i = 0; i < widget.items.length; i++)
                Expanded(
                  child: Container(
                    margin: EdgeInsets.symmetric(horizontal: 2),
                    height: 3,
                    decoration: BoxDecoration(
                      color: i <= _index ? YkColors.accent(context) : Colors.white.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(YkRadius.full),
                    ),
                  ),
                ),
            ],
          )),
        ),
        Positioned(
          right: YkSpacing.sm,
          bottom: YkSpacing.xl,
          child: _masquable(Column(
            children: [
              if (widget.onLike != null)
                _FeedAction(
                  icon: current.isLiked ? Icons.favorite : Icons.favorite_border,
                  label: current.likeCount > 0 ? '${current.likeCount}' : 'Aimer',
                  semanticLabel: 'Aimer',
                  onTap: () => widget.onLike!(current.id),
                ),
              if (widget.onFavorite != null)
                _FeedAction(
                  icon: current.isFavorite ? Icons.bookmark : Icons.bookmark_border,
                  label: current.favoriteCount > 0 ? '${current.favoriteCount}' : 'Favori',
                  semanticLabel: 'Favori',
                  onTap: () => widget.onFavorite!(current.id),
                ),
              if (widget.onPreoccupation != null)
                _FeedAction(
                  icon: Icons.help_outline,
                  label: 'Préoccupation',
                  onTap: () => widget.onPreoccupation!(current.id),
                ),
              _FeedAction(
                icon: Icons.download_outlined,
                label: 'Télécharger',
                onTap: () => widget.onDownload(current.id),
              ),
              if (widget.onSupplements != null)
                _FeedAction(
                  icon: Icons.library_add_outlined,
                  label: 'Suppléments',
                  onTap: () => widget.onSupplements!(current.id),
                ),
            ],
          )),
        ),
      ],
    );
  }

  Widget _masquable(Widget enfant) => IgnorePointer(
        ignoring: !widget.habillageVisible,
        child: AnimatedOpacity(
          opacity: widget.habillageVisible ? 1 : 0,
          duration: YkMotion.fast,
          child: enfant,
        ),
      );
}

class _FeedAction extends StatelessWidget {
  const _FeedAction({required this.icon, required this.label, required this.onTap, this.semanticLabel});

  final IconData icon;
  final String label;
  final String? semanticLabel;
  final VoidCallback onTap;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: YkSpacing.xxs),
      child: Semantics(
        button: true,
        label: semanticLabel ?? label,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Pastille sombre translucide (le flou a été retiré en v1.1.1 :
              // trop coûteux par-dessus une vidéo qui change à chaque image).
              Container(
                width: _size,
                height: _size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.40),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                ),
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              SizedBox(height: YkSpacing.xxs),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, shadows: [Shadow(blurRadius: 4, color: Colors.black54)])),
            ],
          ),
        ),
      ),
    );
  }
}
