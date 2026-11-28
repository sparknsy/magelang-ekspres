class ArticleModel {
  final String id;
  final String title;
  final String slug;
  final String excerpt;
  final String content;
  final String coverUrl;
  final String pdfUrl;
  final int? categoryId;
  final String categoryName;
  final String categorySlug;
  final String authorName;
  final String authorRole;
  final int viewsCount;
  final bool isPremium;
  final String status;
  final DateTime? publishedAt;
  final DateTime? createdAt;

  const ArticleModel({
    required this.id,
    required this.title,
    required this.slug,
    this.excerpt = '',
    required this.content,
    this.coverUrl = '',
    this.pdfUrl = '',
    this.categoryId,
    this.categoryName = 'Berita Utama',
    this.categorySlug = 'berita-utama',
    this.authorName = 'Redaksi Magelang Ekspres',
    this.authorRole = 'Wartawan',
    this.viewsCount = 0,
    this.isPremium = false,
    this.status = 'published',
    this.publishedAt,
    this.createdAt,
  });

  factory ArticleModel.fromJson(Map<String, dynamic> json) {
    final premVal = json['is_premium'];
    final isPrem = premVal == true || premVal == 1 || premVal == '1' || premVal == 'true';

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      if (val is DateTime) return val;
      return DateTime.tryParse(val.toString());
    }

    return ArticleModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      slug: (json['slug'] ?? '').toString(),
      excerpt: (json['excerpt'] ?? json['summary'] ?? '').toString(),
      content: (json['content'] ?? json['body'] ?? '').toString(),
      coverUrl: (json['cover_url'] ?? json['cover_image'] ?? json['coverUrl'] ?? json['thumbnail'] ?? '').toString(),
      pdfUrl: (json['pdf_url'] ?? json['pdfUrl'] ?? '').toString(),
      categoryId: json['category_id'] is num ? (json['category_id'] as num).toInt() : null,
      categoryName: (json['category_name'] ?? json['category'] ?? 'Berita Utama').toString(),
      categorySlug: (json['category_slug'] ?? 'berita-utama').toString(),
      authorName: (json['author_name'] ?? json['author'] ?? 'Redaksi Magelang Ekspres').toString(),
      authorRole: (json['author_role'] ?? 'Wartawan').toString(),
      viewsCount: json['views_count'] is num
          ? (json['views_count'] as num).toInt()
          : (json['views'] is num ? (json['views'] as num).toInt() : 0),
      isPremium: isPrem,
      status: (json['status'] ?? 'published').toString(),
      publishedAt: parseDate(json['published_at'] ?? json['created_at']),
      createdAt: parseDate(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'slug': slug,
      'excerpt': excerpt,
      'content': content,
      'cover_url': coverUrl,
      'pdf_url': pdfUrl,
      'category_id': categoryId,
      'category_name': categoryName,
      'category_slug': categorySlug,
      'author_name': authorName,
      'author_role': authorRole,
      'views_count': viewsCount,
      'is_premium': isPremium,
      'status': status,
      'published_at': publishedAt?.toIso8601String(),
      'created_at': createdAt?.toIso8601String(),
    };
  }

  ArticleModel copyWith({
    String? id,
    String? title,
    String? slug,
    String? excerpt,
    String? content,
    String? coverUrl,
    String? pdfUrl,
    int? categoryId,
    String? categoryName,
    String? categorySlug,
    String? authorName,
    String? authorRole,
    int? viewsCount,
    bool? isPremium,
    String? status,
    DateTime? publishedAt,
    DateTime? createdAt,
  }) {
    return ArticleModel(
      id: id ?? this.id,
      title: title ?? this.title,
      slug: slug ?? this.slug,
      excerpt: excerpt ?? this.excerpt,
      content: content ?? this.content,
      coverUrl: coverUrl ?? this.coverUrl,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      categoryId: categoryId ?? this.categoryId,
      categoryName: categoryName ?? this.categoryName,
      categorySlug: categorySlug ?? this.categorySlug,
      authorName: authorName ?? this.authorName,
      authorRole: authorRole ?? this.authorRole,
      viewsCount: viewsCount ?? this.viewsCount,
      isPremium: isPremium ?? this.isPremium,
      status: status ?? this.status,
      publishedAt: publishedAt ?? this.publishedAt,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
