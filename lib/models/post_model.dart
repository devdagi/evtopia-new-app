/// Blog post from API. Backend: PostResource.
/// Detail response includes optional pdfs, video_links, images.
class PostModel {
  const PostModel({
    required this.id,
    required this.title,
    this.slug,
    this.shortDescription,
    this.description,
    this.banner,
    this.createdAt,
    this.categories = const [],
    this.pdfs,
    this.videoLinks,
    this.images,
    this.language = 'en',
    this.isPaid = false,
    this.price,
    this.locked = false,
    this.languages = const ['en'],
  });

  final int id;
  final String title;
  final String? slug;
  final String? shortDescription;
  final String? description;
  final String? banner;
  final String? createdAt;
  final List<String> categories;
  /// From blog-details: list of { name, size, url }.
  final List<PostPdf>? pdfs;
  final List<String>? videoLinks;
  final List<String>? images;
  /// Language this copy is in ('en' or 'am') and which versions exist.
  final String language;
  final List<String> languages;
  bool get hasAmharic => languages.contains('am');
  /// Paid article: [locked] means only the free paragraphs were sent.
  final bool isPaid;
  final String? price;
  final bool locked;

  static int _int(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0);
  static String? _str(dynamic v) => v?.toString();

  factory PostModel.fromJson(Map<String, dynamic> json) {
    final cats = <String>[];
    final rawCats = json['categories'];
    if (rawCats is List) {
      for (final c in rawCats) {
        if (c is Map && c['name'] != null) {
          cats.add(c['name'].toString());
        } else if (c is String) {
          cats.add(c);
        }
      }
    }
    List<PostPdf>? pdfs;
    if (json['pdfs'] is List) {
      pdfs = [];
      for (final item in json['pdfs'] as List) {
        if (item is Map<String, dynamic>) {
          pdfs.add(PostPdf.fromJson(item));
        } else if (item is Map) {
          pdfs.add(PostPdf.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    List<String>? videoLinks;
    if (json['video_links'] is List) {
      videoLinks = (json['video_links'] as List)
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }
    List<String>? images;
    if (json['images'] is List) {
      images = (json['images'] as List)
          .map((e) => e?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .toList();
    }
    return PostModel(
      id: _int(json['id']),
      title: _str(json['title']) ?? '',
      slug: _str(json['slug']),
      shortDescription: _str(json['short_description']),
      description: _str(json['description']),
      banner: _str(json['banner']),
      createdAt: _str(json['created_at']),
      categories: cats,
      pdfs: pdfs,
      videoLinks: videoLinks,
      images: images,
      language: _str(json['language']) ?? 'en',
      isPaid: json['is_paid'] == true,
      price: _str(json['price']),
      locked: json['locked'] == true,
      languages: json['languages'] is List
          ? (json['languages'] as List).map((e) => e.toString()).toList()
          : const ['en'],
    );
  }
}

class PostPdf {
  const PostPdf({this.name, this.size, this.url});
  final String? name;
  final String? size;
  final String? url;
  static PostPdf fromJson(Map<String, dynamic> json) {
    dynamic raw = json['url'] ?? json['path'];
    String? urlStr = raw?.toString();
    return PostPdf(
      name: json['name']?.toString(),
      size: json['size']?.toString(),
      url: urlStr,
    );
  }
}

/// Article category (blog and knowledge are one set of articles). Backend: GET /api/article-categories.
class ArticleCategory {
  const ArticleCategory({required this.id, required this.name, required this.slug, this.description, this.count = 0});

  final int id;
  final String name;
  final String slug;
  final String? description;
  final int count;

  factory ArticleCategory.fromJson(Map<String, dynamic> json) {
    final id = PostModel._int(json['id']);
    final slug = json['slug']?.toString();
    return ArticleCategory(
      id: id,
      name: json['name']?.toString() ?? '',
      slug: (slug == null || slug.isEmpty) ? '$id' : slug,
      description: json['description']?.toString(),
      count: PostModel._int(json['count']),
    );
  }
}

/// A reader's payment for a paid article (from blog-details "purchase").
class ArticlePurchaseInfo {
  const ArticlePurchaseInfo({required this.status, this.note, this.reference, this.amount, this.createdAt});

  final String status; // pending | approved | rejected
  final String? note;
  final String? reference;
  final String? amount;
  final String? createdAt;

  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';

  static ArticlePurchaseInfo? fromJson(dynamic json) {
    if (json is! Map) return null;
    final status = json['status']?.toString();
    if (status == null || status.isEmpty) return null;
    return ArticlePurchaseInfo(
      status: status,
      note: json['note']?.toString(),
      reference: json['reference']?.toString(),
      amount: json['amount']?.toString(),
      createdAt: json['created_at']?.toString(),
    );
  }
}

/// Where to send money for a paid article (telebirr number or bank account).
class ArticlePaymentAccount {
  const ArticlePaymentAccount({
    required this.id,
    required this.method,
    required this.methodLabel,
    required this.provider,
    required this.accountName,
    required this.accountNumber,
    this.instructions,
  });

  final int id;
  final String method;
  final String methodLabel;
  final String provider;
  final String accountName;
  final String accountNumber;
  final String? instructions;

  factory ArticlePaymentAccount.fromJson(Map<String, dynamic> json) => ArticlePaymentAccount(
        id: json['id'] is int ? json['id'] as int : int.tryParse('${json['id']}') ?? 0,
        method: '${json['method'] ?? ''}',
        methodLabel: '${json['method_label'] ?? json['method'] ?? ''}',
        provider: '${json['provider'] ?? ''}',
        accountName: '${json['account_name'] ?? ''}',
        accountNumber: '${json['account_number'] ?? ''}',
        instructions: json['instructions']?.toString(),
      );
}
