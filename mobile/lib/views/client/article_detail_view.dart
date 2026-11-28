import 'package:flutter/material.dart';
import '../../models/article_model.dart';

class ArticleDetailView extends StatefulWidget {
  final ArticleModel article;

  const ArticleDetailView({super.key, required this.article});

  @override
  State<ArticleDetailView> createState() => _ArticleDetailViewState();
}

class _ArticleDetailViewState extends State<ArticleDetailView> {
  double _fontScale = 1.0;

  @override
  Widget build(BuildContext context) {
    final article = widget.article;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(article.categoryName),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(
            tooltip: 'Kecilkan Font',
            icon: const Icon(Icons.text_decrease_rounded, size: 20),
            onPressed: () {
              if (_fontScale > 0.8) setState(() => _fontScale -= 0.1);
            },
          ),
          IconButton(
            tooltip: 'Perbesar Font',
            icon: const Icon(Icons.text_increase_rounded, size: 20),
            onPressed: () {
              if (_fontScale < 1.5) setState(() => _fontScale += 0.1);
            },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Category & Date Badge
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0284C7).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          article.categoryName,
                          style: const TextStyle(
                            color: Color(0xFF0284C7),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        article.publishedAt != null
                            ? '${article.publishedAt!.day}/${article.publishedAt!.month}/${article.publishedAt!.year}'
                            : 'Baru Saja',
                        style: TextStyle(color: Colors.grey.shade600, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Title
                  Text(
                    article.title,
                    style: TextStyle(
                      fontSize: 24 * _fontScale,
                      fontWeight: FontWeight.w800,
                      height: 1.25,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Author Info
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: const Color(0xFF0F172A),
                        child: Text(
                          article.authorName.isNotEmpty ? article.authorName[0] : 'M',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            article.authorName,
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          Text(
                            article.authorRole,
                            style: TextStyle(color: Colors.grey.shade500, fontSize: 11),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Cover Image
                  if (article.coverUrl.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        article.coverUrl,
                        width: double.infinity,
                        height: 380,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Excerpt
                  if (article.excerpt.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Text(
                        article.excerpt,
                        style: TextStyle(
                          fontSize: 14 * _fontScale,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFF334155),
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ],

                  // Content Body
                  Text(
                    article.content,
                    style: TextStyle(
                      fontSize: 15 * _fontScale,
                      height: 1.7,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
