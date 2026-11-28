class PublicationModel {
  final String id;
  final String title;
  final String publicationDate;
  final String coverUrl;
  final String pdfUrl;
  final bool isPremium;
  final String status;
  final int totalPages;
  final List<dynamic> articles;
  final DateTime? createdAt;

  const PublicationModel({
    required this.id,
    required this.title,
    required this.publicationDate,
    this.coverUrl = '',
    this.pdfUrl = '',
    this.isPremium = true,
    this.status = 'published',
    this.totalPages = 8,
    this.articles = const [],
    this.createdAt,
  });

  String get dateLabel => publicationDate.isNotEmpty ? publicationDate : 'Edisi Terkini';
  String get editionLabel => 'Edisi Digital ME';
  String get priceLabel => isPremium ? 'Premium / Berlangganan' : 'Bebas Akses (Free)';

  factory PublicationModel.fromJson(Map<String, dynamic> json) {
    final premVal = json['is_premium'];
    final isPrem = premVal == true || premVal == 1 || premVal == '1' || premVal == 'true';

    DateTime? parseDate(dynamic val) {
      if (val == null) return null;
      if (val is DateTime) return val;
      return DateTime.tryParse(val.toString());
    }

    List<dynamic> parsedArticles = [];
    if (json['articles'] != null) {
      if (json['articles'] is List) {
        parsedArticles = json['articles'] as List;
      }
    }

    return PublicationModel(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      publicationDate: (json['publication_date'] ?? json['date'] ?? '').toString(),
      coverUrl: (json['cover_url'] ?? json['coverUrl'] ?? json['thumbnail'] ?? '').toString(),
      pdfUrl: (json['pdf_url'] ?? json['pdfUrl'] ?? '').toString(),
      isPremium: isPrem,
      status: (json['status'] ?? 'published').toString(),
      totalPages: json['total_pages'] is num
          ? (json['total_pages'] as num).toInt()
          : (json['pages'] is num ? (json['pages'] as num).toInt() : 8),
      articles: parsedArticles,
      createdAt: parseDate(json['created_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'publication_date': publicationDate,
      'cover_url': coverUrl,
      'pdf_url': pdfUrl,
      'is_premium': isPremium,
      'status': status,
      'total_pages': totalPages,
      'articles': articles,
      'created_at': createdAt?.toIso8601String(),
    };
  }

  PublicationModel copyWith({
    String? id,
    String? title,
    String? publicationDate,
    String? coverUrl,
    String? pdfUrl,
    bool? isPremium,
    String? status,
    int? totalPages,
    List<dynamic>? articles,
    DateTime? createdAt,
  }) {
    return PublicationModel(
      id: id ?? this.id,
      title: title ?? this.title,
      publicationDate: publicationDate ?? this.publicationDate,
      coverUrl: coverUrl ?? this.coverUrl,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      isPremium: isPremium ?? this.isPremium,
      status: status ?? this.status,
      totalPages: totalPages ?? this.totalPages,
      articles: articles ?? this.articles,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
