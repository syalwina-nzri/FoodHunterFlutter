import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../core/crowd_vote.dart';
import '../core/geo.dart';
import '../core/typical_hours.dart';

import '../models/app_notification.dart';
import '../models/crowd_report.dart';
import '../models/food_stall.dart';
import '../models/review.dart';
import 'image_upload_service.dart';
import 'osm_places_service.dart';

/// All Firestore / Storage access. Collections & field names are identical to
/// the original Android app so existing data keeps working:
///   users, food_stalls, reviews, crowd_reports
class FirestoreService {
  FirestoreService._();
  static final instance = FirestoreService._();

  final _db = FirebaseFirestore.instance;
  final _auth = FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;

  // ------------------------------------------------------------------
  // STALLS
  // ------------------------------------------------------------------

  /// Loads every stall document and converts it to a [FoodStall].
  Future<Map<String, FoodStall>> fetchStalls(double lat, double lng) async {
    final snap = await _db.collection('food_stalls').get();
    final result = <String, FoodStall>{};
    for (final doc in snap.docs) {
      try {
        final d = doc.data();
        final name = d['stallName'] as String?;
        if (name == null || name.isEmpty) continue; // incomplete stub doc

        final week = (d['weeklyHours'] as List?)?.cast<String>();
        final stall = FoodStall(
          id: doc.id,
          name: name,
          location: d['location'] as String? ?? '',
          price: d['priceRange'] as String? ?? FoodStall.unknownPrice,
          openingHours: week?.length == 7
              ? week![DateTime.now().weekday - 1]
              : d['operatingHours'] as String? ?? 'Unknown',
          description: d['description'] as String? ?? '',
          imageUrl: d['imageUrl'] as String? ?? '',
          imageUrls: (d['imageUrls'] as List?)?.cast<String>().toList(),
          addedBy: d['addedBy'] as String?,
          // `isSeeded` docs come from tool/seed_stalls.dart (real places around
          // UiTM). They are shown like community stalls; only stale lazily-cached
          // Google copies (isFromGoogleAPI without isSeeded) are hidden.
          isUserAdded: d['isFromGoogleAPI'] != true,
          isFromGoogle: d['isFromGoogleAPI'] == true && d['isSeeded'] != true,
          crowd: (d['crowdLevel'] as String?)?.isNotEmpty == true
              ? d['crowdLevel'] as String
              : 'low',
          rating: (d['rating'] as num?)?.toDouble() ?? 0,
          reviewCount: (d['reviewCount'] as num?)?.toInt() ?? 0,
          tags: (d['tags'] as List?)?.cast<String>().toList() ?? [],
        );
        if (week?.length == 7) stall.weeklyHours = week;
        if (d['isSeeded'] == true && !stall.hasKnownHours) {
          stall.estimatedHours = typicalHours(name);
        }
        if (stall.tags.isEmpty) stall.tags = ['Food', 'Campus'];
        final la = (d['latitude'] as num?)?.toDouble();
        final lo = (d['longitude'] as num?)?.toDouble();
        if (la != null && lo != null) {
          stall.latitude = la;
          stall.longitude = lo;
          stall.distanceInMeters = distanceMeters(lat, lng, la, lo);
        }
        result[doc.id] = stall;
      } catch (_) {/* skip malformed doc */}
    }
    return result;
  }

  /// Average rating from the top-level `reviews` collection.
  Future<({double avg, int count})> computeRating(String stallId) async {
    final snap =
        await _db.collection('reviews').where('stallId', isEqualTo: stallId).get();
    double total = 0;
    int n = 0;
    for (final d in snap.docs) {
      final r = (d.data()['rating'] as num?)?.toDouble();
      if (r != null) {
        total += r;
        n++;
      }
    }
    return (avg: n == 0 ? 0.0 : total / n, count: n);
  }

  /// Google-Places stalls are not in Firestore until someone reviews/reports.
  /// Create the document (keyed by place_id) so ratings/crowd can be stored.
  Future<void> ensureStallDocument(FoodStall stall) async {
    final ref = _db.collection('food_stalls').doc(stall.id);
    final snap = await ref.get();
    if (snap.exists && (snap.data()?['stallName'] as String?)?.isNotEmpty == true) return;
    await ref.set({
      'stallId': stall.id,
      'stallName': stall.name,
      'location': stall.location.isEmpty ? 'Unknown' : stall.location,
      'priceRange': stall.price,
      'operatingHours': stall.openingHours,
      'description': stall.id.startsWith(OsmPlacesService.idPrefix)
          ? 'From OpenStreetMap'
          : 'From Google Places API',
      'imageUrl': stall.imageUrl,
      'latitude': stall.latitude,
      'longitude': stall.longitude,
      'crowdLevel': stall.crowd,
      'rating': stall.rating,
      'reviewCount': stall.reviewCount,
      'addedBy': currentUser?.uid,
      'timestamp': FieldValue.serverTimestamp(),
      'isFromGoogleAPI': true,
      'tags': <String>[],
    }, SetOptions(merge: true));
  }

  /// Returns how many photos failed to upload (the stall itself is always saved).
  Future<int> addStall({
    required String name,
    required String location,
    required String priceRange,
    required String operatingHours,
    required String description,
    required double latitude,
    required double longitude,
    required List<String> tags,
    required List<File> photos,
  }) async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    final ref = await _db.collection('food_stalls').add({
      'stallName': name,
      'location': location,
      'priceRange': priceRange,
      'operatingHours': operatingHours,
      'description': description,
      'addedBy': user.uid,
      'latitude': latitude,
      'longitude': longitude,
      'timestamp': FieldValue.serverTimestamp(),
      'crowdLevel': 'low',
      'tags': tags,
      'rating': 0,
      'reviewCount': 0,
    });
    await ref.update({'locationId': ref.id});

    final urls = <String>[];
    for (final photo in photos) {
      try {
        urls.add(await ImageUploadService.upload(photo, folder: 'food_stalls/${ref.id}'));
      } catch (_) {/* keep going; stall is already saved */}
    }
    if (urls.isNotEmpty) await ref.update({'imageUrl': urls.first, 'imageUrls': urls});
    return photos.length - urls.length;
  }

  /// Updates a stall the user added. New photos replace the old ones.
  /// Returns how many photos failed to upload.
  Future<int> updateStall(
    FoodStall stall, {
    required String name,
    required String location,
    required String priceRange,
    required String operatingHours,
    required String description,
    required double latitude,
    required double longitude,
    required List<File> newPhotos,
  }) async {
    final ref = _db.collection('food_stalls').doc(stall.id);
    await ref.update({
      'stallName': name,
      'location': location,
      'priceRange': priceRange,
      'operatingHours': operatingHours,
      'description': description,
      'latitude': latitude,
      'longitude': longitude,
    });
    final urls = <String>[];
    for (final photo in newPhotos) {
      try {
        urls.add(await ImageUploadService.upload(photo, folder: 'food_stalls/${stall.id}'));
      } catch (_) {/* details are already saved */}
    }
    if (urls.isNotEmpty) {
      await ref.update({'imageUrl': urls.first, 'imageUrls': urls});
    }
    return newPhotos.length - urls.length;
  }

  Future<void> deleteStall(String id) => _db.collection('food_stalls').doc(id).delete();

  Stream<List<FoodStall>> myStalls(String uid) => _db
      .collection('food_stalls')
      .where('addedBy', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs
          .where((d) => d.data()['isFromGoogleAPI'] != true)
          .map((d) {
        final m = d.data();
        return FoodStall(
          id: d.id,
          name: m['stallName'] as String? ?? '',
          location: m['location'] as String? ?? '',
          price: m['priceRange'] as String? ?? '',
          openingHours: m['operatingHours'] as String? ?? '',
          description: m['description'] as String? ?? '',
          imageUrl: m['imageUrl'] as String? ?? '',
          imageUrls: (m['imageUrls'] as List?)?.cast<String>().toList(),
          latitude: (m['latitude'] as num?)?.toDouble() ?? 0,
          longitude: (m['longitude'] as num?)?.toDouble() ?? 0,
          isUserAdded: true,
        );
      }).toList());

  // ------------------------------------------------------------------
  // REVIEWS
  // ------------------------------------------------------------------

  Future<List<Review>> reviewsForStall(String stallId) async {
    final snap =
        await _db.collection('reviews').where('stallId', isEqualTo: stallId).get();
    final list = snap.docs.map(Review.fromDoc).toList();
    list.sort((a, b) => (b.timestamp ?? DateTime(0)).compareTo(a.timestamp ?? DateTime(0)));
    return list;
  }

  Future<List<Review>> myReviews(String uid) async {
    final snap = await _db.collection('reviews').where('userId', isEqualTo: uid).get();
    final list = snap.docs.map(Review.fromDoc).toList();
    list.sort((a, b) => (b.timestamp ?? DateTime(0)).compareTo(a.timestamp ?? DateTime(0)));
    return list;
  }

  Future<({double avg, int count, bool photoFailed})> submitReview({
    required FoodStall stall,
    required int rating,
    required String comment,
    required List<String> tags,
    File? photo,
  }) async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    await ensureStallDocument(stall);

    final data = <String, dynamic>{
      'stallId': stall.id,
      'stallName': stall.name,
      'userId': user.uid,
      'userName': user.displayName ?? 'User',
      'rating': rating,
      'comment': comment,
      'tags': tags,
      'timestamp': Timestamp.now(),
    };

    var photoFailed = false;
    if (photo != null) {
      try {
        data['photoUrl'] = await ImageUploadService.upload(photo, folder: 'reviews/${stall.id}');
      } catch (_) {
        photoFailed = true; // review is still saved without the photo
      }
    }

    final doc = await _db.collection('reviews').add(data);
    await doc.update({'reviewId': doc.id});
    final r = await updateStallRating(stall.id);
    return (avg: r.avg, count: r.count, photoFailed: photoFailed);
  }

  Future<({double avg, int count})> deleteReview(Review review) async {
    await _db.collection('reviews').doc(review.id).delete();
    return updateStallRating(review.stallId);
  }

  Future<({double avg, int count})> updateStallRating(String stallId) async {
    final r = await computeRating(stallId);
    await _db
        .collection('food_stalls')
        .doc(stallId)
        .set({'rating': r.avg, 'reviewCount': r.count}, SetOptions(merge: true));
    return r;
  }

  // ------------------------------------------------------------------
  // CROWD REPORTS
  // ------------------------------------------------------------------

  /// Saves the report and applies the voting rule in crowd_vote.dart. Returns
  /// the stall's status afterwards and how many people back [level] right now.
  Future<({String crowd, int votes})> submitCrowdReport({
    required FoodStall stall,
    required String level,
    required String note,
  }) async {
    final user = currentUser;
    if (user == null) throw Exception('Please login first');

    await ensureStallDocument(stall);

    final doc = await _db.collection('crowd_reports').add({
      'userId': user.uid,
      'userName': user.displayName ?? 'User',
      'stallId': stall.id,
      'stallName': stall.name,
      'crowdLevel': level,
      'crowdScore': _score(level),
      'timestamp': FieldValue.serverTimestamp(),
      'note': note,
    });
    await doc.update({'reportId': doc.id});

    final reports = await _db
        .collection('crowd_reports')
        .where('stallId', isEqualTo: stall.id)
        .get();
    final now = DateTime.now();
    final tally = tallyCrowd([
      for (final r in reports.docs)
        (
          user: r.data()['userId'] as String? ?? r.id,
          level: r.data()['crowdLevel'] as String? ?? '',
          at: (r.data()['timestamp'] as Timestamp?)?.toDate() ?? now,
        )
    ], now);
    final decided = decideCrowd(tally);
    if (decided != null) {
      await _db
          .collection('food_stalls')
          .doc(stall.id)
          .set({'crowdLevel': decided}, SetOptions(merge: true));
    }
    return (crowd: decided ?? stall.crowd, votes: tally[level] ?? 0);
  }

  static int _score(String level) => switch (level) {
        'low' => 1,
        'moderate' => 2,
        'high' => 3,
        _ => 0,
      };

  Future<List<CrowdReport>> myReports(String uid) async {
    final snap =
        await _db.collection('crowd_reports').where('userId', isEqualTo: uid).get();
    final list = snap.docs.map(CrowdReport.fromDoc).toList();
    list.sort((a, b) => (b.timestamp ?? DateTime(0)).compareTo(a.timestamp ?? DateTime(0)));
    return list;
  }

  // ------------------------------------------------------------------
  // USERS
  // ------------------------------------------------------------------

  Future<Map<String, dynamic>?> getUserDoc(String uid) async {
    final s = await _db.collection('users').doc(uid).get();
    return s.data();
  }

  Future<void> createUserDoc(User user, String displayName, String studentId) {
    return _db.collection('users').doc(user.uid).set({
      'userId': user.uid,
      'displayName': displayName,
      'studentId': studentId,
      'email': user.email,
      'joinedDate': Timestamp.now(),
      'profileImageUrl': '',
    });
  }

  Future<void> updateUserProfile(String uid,
      {String? displayName, String? studentId}) async {
    final user = currentUser;
    final updates = <String, dynamic>{
      'displayName': ?displayName,
      'studentId': ?studentId,
      'email': ?user?.email,
    };
    await _db.collection('users').doc(uid).set(updates, SetOptions(merge: true));
    if (displayName != null) await user?.updateDisplayName(displayName);
  }

  Future<String> uploadProfilePhoto(String uid, File file) async {
    final url = await ImageUploadService.upload(file, folder: 'profile_pictures');
    await _db
        .collection('users')
        .doc(uid)
        .set({'profileImageUrl': url}, SetOptions(merge: true));
    return url;
  }

  Future<void> removeProfilePhoto(String uid) => _db
      .collection('users')
      .doc(uid)
      .set({'profileImageUrl': ''}, SetOptions(merge: true));

  Future<({int reviews, int reports, int locations})> profileStats(String uid) async {
    final r = await _db.collection('reviews').where('userId', isEqualTo: uid).count().get();
    final c =
        await _db.collection('crowd_reports').where('userId', isEqualTo: uid).count().get();
    final l = await _db.collection('food_stalls').where('addedBy', isEqualTo: uid).get();
    final added = l.docs.where((d) => d.data()['isFromGoogleAPI'] != true).length;
    return (reviews: r.count ?? 0, reports: c.count ?? 0, locations: added);
  }

  // ------------------------------------------------------------------
  // NOTIFICATIONS (derived from live collections, like AlertsFragment)
  // ------------------------------------------------------------------

  Stream<List<AppNotification>> crowdNotifications() => _db
      .collection('crowd_reports')
      .orderBy('timestamp', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map((d) {
            final m = d.data();
            final stall = m['stallName'] as String?;
            final level = m['crowdLevel'] as String?;
            if (stall == null || level == null) return null;
            final by = m['userName'] as String?;
            return AppNotification(
              id: d.id,
              type: NotificationType.crowd,
              title:
                  '📍 $stall is now $level crowd${by != null && by.isNotEmpty ? ' (by $by)' : ''}',
              timestamp: (m['timestamp'] as Timestamp?)?.toDate(),
            );
          }).whereType<AppNotification>().toList());

  Stream<List<AppNotification>> reviewNotifications() => _db
      .collection('reviews')
      .orderBy('timestamp', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.map((d) {
            final m = d.data();
            final stall = (m['stallName'] as String?)?.isNotEmpty == true
                ? m['stallName']
                : 'a stall';
            final user =
                (m['userName'] as String?)?.isNotEmpty == true ? m['userName'] : 'Someone';
            final rating = (m['rating'] as num?)?.toInt() ?? 0;
            return AppNotification(
              id: d.id,
              type: NotificationType.review,
              title: '⭐ $user rated $stall $rating stars',
              timestamp: (m['timestamp'] as Timestamp?)?.toDate(),
            );
          }).toList());

  Stream<List<AppNotification>> locationNotifications() => _db
      .collection('food_stalls')
      .orderBy('timestamp', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => s.docs.where((d) => d.data()['isFromGoogleAPI'] != true).map((d) {
            final m = d.data();
            final name = m['stallName'] as String?;
            if (name == null || name.isEmpty) return null;
            return AppNotification(
              id: d.id,
              type: NotificationType.location,
              title: '🆕 New location added: $name',
              timestamp: (m['timestamp'] as Timestamp?)?.toDate(),
            );
          }).whereType<AppNotification>().toList());
}
