import 'package:cloud_firestore/cloud_firestore.dart';

/// Model representing a shared health report with temporary access
class SharedReport {
  final String id;
  final String ownerId;
  final String url; // Web URL (for future use)
  final String pdfUrl; // Direct PDF download URL from Firebase Storage
  final DateTime createdAt;
  final DateTime expiresAt;
  final bool used;
  final String? notes;
  final int viewCount; // Track how many times accessed
  final DateTime? lastViewedAt;

  SharedReport({
    required this.id,
    required this.ownerId,
    required this.url,
    required this.pdfUrl,
    required this.createdAt,
    required this.expiresAt,
    this.used = false,
    this.notes,
    this.viewCount = 0,
    this.lastViewedAt,
  });

  /// Create from Firestore document
  factory SharedReport.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>;
    return SharedReport(
      id: doc.id,
      ownerId: data['ownerId'] as String,
      url: data['url'] as String,
      pdfUrl: data['pdfUrl'] as String? ?? data['url'] as String, // Fallback to url
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      expiresAt: (data['expiresAt'] as Timestamp).toDate(),
      used: data['used'] as bool? ?? false,
      notes: data['notes'] as String?,
      viewCount: data['viewCount'] as int? ?? 0,
      lastViewedAt: data['lastViewedAt'] != null 
          ? (data['lastViewedAt'] as Timestamp).toDate() 
          : null,
    );
  }

  /// Convert to Firestore document
  Map<String, dynamic> toFirestore() {
    return {
      'ownerId': ownerId,
      'url': url,
      'pdfUrl': pdfUrl,
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'used': used,
      'notes': notes,
      'viewCount': viewCount,
      if (lastViewedAt != null) 'lastViewedAt': Timestamp.fromDate(lastViewedAt!),
    };
  }

  /// Check if report is still valid (not used and not expired)
  bool get isValid {
    return !used && DateTime.now().isBefore(expiresAt);
  }

  /// Check if report has expired
  bool get isExpired {
    return DateTime.now().isAfter(expiresAt);
  }

  /// Get remaining time until expiry
  Duration get remainingTime {
    if (isExpired) return Duration.zero;
    return expiresAt.difference(DateTime.now());
  }

  /// Create a copy with updated fields
  SharedReport copyWith({
    String? id,
    String? ownerId,
    String? url,
    String? pdfUrl,
    DateTime? createdAt,
    DateTime? expiresAt,
    bool? used,
    String? notes,
    int? viewCount,
    DateTime? lastViewedAt,
  }) {
    return SharedReport(
      id: id ?? this.id,
      ownerId: ownerId ?? this.ownerId,
      url: url ?? this.url,
      pdfUrl: pdfUrl ?? this.pdfUrl,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      used: used ?? this.used,
      notes: notes ?? this.notes,
      viewCount: viewCount ?? this.viewCount,
      lastViewedAt: lastViewedAt ?? this.lastViewedAt,
    );
  }
}

