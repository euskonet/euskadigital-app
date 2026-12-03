import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/feed_repository.dart';
import '../widgets/brand_header.dart';
import '../widgets/common.dart';
import '../widgets/news_card.dart';

class NewsScreen extends StatelessWidget {
  const NewsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final feeds = context.watch<FeedRepository>();
    final state = feeds.news;

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => feeds.refresh(FeedRepository.newsId, force: true),
        child: CustomScrollView(
          slivers: [
            BrandSliverAppBar(feeds.config.news.title),
            if (state.error != null && state.feed != null) SliverToBoxAdapter(child: InlineNotice(state.error!)),
            if (state.feed == null && state.loading)
              const SliverFillRemaining(hasScrollBody: false, child: Center(child: CircularProgressIndicator()))
            else if (state.items.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: MessageView(
                  icon: Icons.newspaper_rounded,
                  title: state.feed == null ? 'No se han podido cargar las noticias' : 'No hay noticias',
                  message: state.error,
                  actionLabel: 'Reintentar',
                  onAction: () => feeds.refresh(FeedRepository.newsId, force: true),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.only(top: 4, bottom: 24),
                sliver: SliverList.separated(
                  itemCount: state.items.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 20, endIndent: 20),
                  itemBuilder: (_, i) => NewsRow(item: state.items[i]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
