import 'package:flutter_test/flutter_test.dart';

import 'package:evtopia/models/notification_model.dart';
import 'package:evtopia/models/user_model.dart';
import 'package:evtopia/providers/auth_provider.dart';
import 'package:evtopia/utils/safe_url.dart';

void main() {
  group('AuthState', () {
    test('isAuthenticated requires user id > 0', () {
      expect(const AuthState().isAuthenticated, isFalse);
      expect(
        const AuthState(
          user: UserModel(id: 0, name: 'x', email: 'x@y.com'),
        ).isAuthenticated,
        isFalse,
      );
      expect(
        const AuthState(
          user: UserModel(id: 5, name: 'Ada', email: 'a@b.com'),
        ).isAuthenticated,
        isTrue,
      );
    });

    test('copyWith can clear nullable fields', () {
      const withPending = AuthState(
        pendingVerificationEmail: 'a@b.com',
        errorMessage: 'err',
      );
      final cleared = withPending.copyWith(
        pendingVerificationEmail: null,
        errorMessage: null,
      );
      expect(cleared.pendingVerificationEmail, isNull);
      expect(cleared.errorMessage, isNull);
    });

    test('canShowMainApp for guest skip', () {
      const guest = AuthState(isSkipped: true);
      expect(guest.canShowMainApp, isTrue);
      expect(guest.isAuthenticated, isFalse);
    });
  });

  group('NotificationModel', () {
    test('parses string ids safely', () {
      final n = NotificationModel.fromJson({
        'id': '42',
        'title': 'Hello',
        'content': 'World',
        'time': 'now',
        'is_read': 1,
      });
      expect(n.id, 42);
      expect(n.isRead, isTrue);
      expect(n.title, 'Hello');
    });

    test('parses int ids', () {
      final n = NotificationModel.fromJson({
        'id': 7,
        'title': 'T',
        'content': 'C',
        'time': 't',
        'is_read': false,
      });
      expect(n.id, 7);
      expect(n.isRead, isFalse);
    });
  });

  group('safe_url', () {
    test('allowlists http https tel mailto', () {
      expect(isAllowedUri(Uri.parse('https://evtopia.co')), isTrue);
      expect(isAllowedUri(Uri.parse('http://evtopia.co')), isTrue);
      expect(isAllowedUri(Uri.parse('tel:+123')), isTrue);
      expect(isAllowedUri(Uri.parse('mailto:a@b.com')), isTrue);
      expect(isAllowedUri(Uri.parse('javascript:alert(1)')), isFalse);
      expect(isAllowedUri(Uri.parse('intent://foo')), isFalse);
      expect(parseAllowedUrl('sms:123'), isNull);
    });
  });
}
