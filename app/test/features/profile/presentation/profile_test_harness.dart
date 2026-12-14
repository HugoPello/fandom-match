import 'dart:async';
import 'dart:convert';

import 'package:fandom_match/core/router/app_router.dart';
import 'package:fandom_match/core/theme/app_theme.dart';
import 'package:fandom_match/features/auth/data/auth_repository.dart';
import 'package:fandom_match/features/profile/data/profile_repository.dart';
import 'package:fandom_match/features/profile/presentation/avatar_picker.dart';
import 'package:fandom_match/features/profile/presentation/onboarding_screen.dart';
import 'package:fandom_match/features/profile/presentation/profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// PNG válido de 1x1 px.
final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class FakeAvatarPicker implements AvatarPicker {
  FakeAvatarPicker([this.result]);

  PickedAvatar? result;
  int calls = 0;

  @override
  Future<PickedAvatar?> pickFromGallery() async {
    calls++;
    return result;
  }
}

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    AuthUserSummary? initialUser = const AuthUserSummary(
      id: LocalProfileRepository.localUserId,
      email: 'test@fandommatch.local',
    ),
  }) : _currentUser = initialUser;

  final StreamController<AuthUserSummary?> _controller =
      StreamController<AuthUserSummary?>.broadcast();

  AuthUserSummary? _currentUser;
  int signOutCalls = 0;

  @override
  AuthUserSummary? get currentUser => _currentUser;

  @override
  Stream<AuthUserSummary?> watchAuthState() => _controller.stream;

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) async {}

  @override
  Future<AuthSignUpResult> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    final user = AuthUserSummary(
      id: 'fake-user',
      email: email,
      displayName: displayName,
    );
    _currentUser = user;
    _controller.add(user);
    return AuthSignUpResult(user: user);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _currentUser = null;
    _controller.add(null);
  }
}

void useNarrowViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(320, 680);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Monta onboarding/perfil con un router mínimo y repos sustituibles.
Future<void> pumpProfileApp(
  WidgetTester tester, {
  required ProfileRepository repository,
  required String initialLocation,
  AvatarPicker? picker,
  AuthRepository? auth,
}) async {
  final router = GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.discover,
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('DISCOVER'))),
      ),
      GoRoute(
        path: AppRoutes.login,
        builder: (context, state) =>
            const Scaffold(body: Center(child: Text('LOGIN'))),
      ),
    ],
  );
  addTearDown(router.dispose);

  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        profileRepositoryProvider.overrideWithValue(repository),
        avatarPickerProvider.overrideWithValue(picker ?? FakeAvatarPicker()),
        authRepositoryProvider.overrideWithValue(auth ?? FakeAuthRepository()),
      ],
      child: MaterialApp.router(
        theme: AppTheme.darkTheme,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Hace scroll hasta el widget y lo pulsa.
Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
