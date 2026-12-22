import 'package:bloc_test/bloc_test.dart';
import 'package:click_up/features/auth/bloc/auth_bloc.dart';
import 'package:click_up/features/auth/presentation/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  late MockAuthBloc auth;

  setUpAll(() => registerFallbackValue(const LogoutRequested()));

  setUp(() {
    auth = MockAuthBloc();
    whenListen(auth, const Stream<AuthState>.empty(), initialState: const Unauthenticated());
  });

  Widget app() => BlocProvider<AuthBloc>.value(value: auth, child: const MaterialApp(home: LoginPage()));

  testWidgets('validates input before logging in', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('Log in').last);
    await tester.pump();
    expect(find.text('Enter a valid email'), findsOneWidget);
    verifyNever(() => auth.add(any()));
  });

  testWidgets('dispatches LoginRequested with trimmed email', (tester) async {
    await tester.pumpWidget(app());
    await tester.enterText(find.byKey(const Key('login_email')), '  me@test.dev ');
    await tester.enterText(find.byKey(const Key('login_password')), 'password123');
    await tester.tap(find.text('Log in').last);
    await tester.pump();
    verify(() => auth.add(const LoginRequested('me@test.dev', 'password123'))).called(1);
  });

  testWidgets('shows server error in a snackbar', (tester) async {
    whenListen(auth, Stream.value(const Unauthenticated(error: 'Email or password is incorrect')),
        initialState: const Unauthenticated());
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('Email or password is incorrect'), findsOneWidget);
  });
}
