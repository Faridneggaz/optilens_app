import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:optilens/core/auth/auth_events.dart';
import 'package:optilens/core/network/api_client.dart';
import 'package:optilens/domain/failures/failures.dart';

void main() {
  setUp(() {
    AuthEvents.onInvalidSession = null;
    AuthEvents.resetGuards();
  });
  tearDown(() {
    AuthEvents.onInvalidSession = null;
    AuthEvents.resetGuards();
  });

  test(
    'an event before handler registration does not block subsequent expiry',
    () {
      AuthEvents.notifyInvalidSession();
      var calls = 0;
      AuthEvents.onInvalidSession = () => calls++;
      AuthEvents.notifyInvalidSession();
      AuthEvents.notifyInvalidSession();
      expect(calls, 1);
      AuthEvents.resetGuards();
      AuthEvents.notifyInvalidSession();
      expect(calls, 2);
    },
  );

  for (final employee in [false, true]) {
    test(
      'a late ${employee ? "employee" : "customer"} response cannot expire the new session',
      () async {
        final response = Completer<http.Response>();
        var token = 'old-session';
        var logouts = 0;
        AuthEvents.onInvalidSession = () => logouts++;
        final api = ApiClient(
          tokenProvider: () => employee ? token : '',
          customerSessionProvider: () => employee ? '' : token,
          httpClient: MockClient((_) => response.future),
        );
        final request = employee
            ? api.getMobile('get_tasks')
            : api.getCustomerMethod('get_customer_invoices');
        final result = expectLater(
          request,
          throwsA(isA<InvalidSessionException>()),
        );
        token = 'new-session';
        AuthEvents.resetGuards();
        response.complete(
          http.Response('{"message":{"error":"Invalid session"}}', 200),
        );
        await result;
        expect(logouts, 0);
      },
    );
  }
}
