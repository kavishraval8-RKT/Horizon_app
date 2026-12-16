import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_app/services/horizon_service.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('backend errors read as plain language', () {
    expect(
      friendlyError(http.ClientException('offline')),
      contains('Check your connection'),
    );
    expect(
      friendlyError(
        const AuthException(
          'Invalid login credentials',
          code: 'invalid_credentials',
        ),
      ),
      'The email or password is incorrect.',
    );
    expect(
      friendlyError(const StockRejected('Only 2 available.', 'part')),
      'Only 2 available.',
    );
    expect(
      friendlyError(
        const PostgrestException(message: 'booking_no_overlap', code: '23P01'),
      ),
      'That slot overlaps an existing booking.',
    );
    expect(
      friendlyError(Exception('boom')),
      'Something went wrong. Please try again.',
    );
  });
}
