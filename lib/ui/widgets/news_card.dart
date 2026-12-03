import 'package:flutter/material.dart';

import '../../models/episode.dart';
import '../../services/feed_parser.dart';
import '../format.dart';
import '../screens/article_screen.dart';
import 'artwork.dart';
import 'net_image.dart';

/// Tarjeta de noticia. En modo compacto, imagen pequeña a la izquierda.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.item, this.compact = false});
  final Episode item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final excerpt = FeedParser.stripHtml(item.description ?? '').replaceAll('\n', ' ');
    void open() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArticleScreen(item: item)));

    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(formatDate(item.pubDate), style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary)),
        const SizedBox(height: 4),
        Text(item.title,
            maxLines: compact ? 3 : 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium),
        if (!compact && excerpt.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(excerpt,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ],
    );

    return Card(
      child: InkWell(
        onTap: open,
        child: compact
            ? Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    if (item.imageUrl != null) ...[
                      Artwork(url: item.imageUrl, fallbackIcon: Icons.newspaper_rounded, size: 80),
                      const SizedBox(width: 14),
                    ],
                    Expanded(child: texts),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (item.imageUrl != null)
                    // Imagen entera, con su proporción original (sin recortar).
                    NetImage(
                      imageUrl: item.imageUrl!,
                      width: double.infinity,
                      fit: BoxFit.fitWidth,
                      placeholder: (_, _) => AspectRatio(
                        aspectRatio: 1,
                        child: Container(color: scheme.surfaceContainerHighest),
                      ),
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  Padding(padding: const EdgeInsets.all(16), child: texts),
                ],
              ),
      ),
    );
  }
}

/// Fila de noticia para el listado: imagen a la izquierda (entera, en un
/// hueco cuadrado) y a la derecha fecha, titular y extracto.
class NewsRow extends StatelessWidget {
  const NewsRow({super.key, required this.item});
  final Episode item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final excerpt = FeedParser.stripHtml(item.description ?? '').replaceAll('\n', ' ');
    return InkWell(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ArticleScreen(item: item))),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Artwork(url: item.imageUrl, fallbackIcon: Icons.newspaper_rounded, size: 112, radius: 14),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(formatDate(item.pubDate), style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary)),
                  const SizedBox(height: 4),
                  // Titular completo, sin cortar.
                  Text(item.title, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, height: 1.25)),
                  if (excerpt.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(excerpt,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
