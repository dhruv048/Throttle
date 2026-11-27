import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'providers/core.dart';
import 'providers/navigation.dart';
import 'providers/recorder.dart';
import 'screens/auth_gate.dart';
import 'services/push.dart';
import 'screens/discover_screen.dart';
import 'screens/home_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/record_screen.dart';
import 'providers/settings.dart';
import 'theme.dart';
import 'units.dart';
import 'widgets/bottom_nav.dart';
import 'widgets/throttle_mark.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark,
  ));

  if (!SupabaseConfig.isConfigured) {
    debugPrint(
      'Supabase is not configured. Set SUPABASE_URL / SUPABASE_ANON_KEY '
      '(see supabase/README.md).',
    );
  } else {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      publishableKey: SupabaseConfig.anonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  await Push.init();

  runApp(const ProviderScope(retry: noRetry, child: ThrottleApp()));
}

class ThrottleApp extends ConsumerWidget {
  const ThrottleApp({super.key, this.home});

  /// Shown instead of the signed-in app (tests).
  final Widget? home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final units = ref.watch(unitsProvider);
    return MaterialApp(
      title: 'Throttle — Ride, record, share',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      // Km or miles, on every page. The phone's larger text sizes go up to
      // 1.2×: beyond that the ride stats and map overlays can't fit.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child:
            UnitsScope(units: units, child: child ?? const SizedBox.shrink()),
      ),
      home: home ??
          (SupabaseConfig.isConfigured
              ? const AuthGate(child: Shell())
              : const _MissingConfigScreen()),
    );
  }
}

class _MissingConfigScreen extends StatelessWidget {
  const _MissingConfigScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ThrottleMark(size: 28, color: ThrottleMark.ink),
              const SizedBox(height: 12),
              const Text(
                'Add your Supabase URL and anon key, then restart the app.\n\n'
                'See supabase/README.md for setup steps.',
                style: TextStyle(height: 1.45),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});

  @override
  ConsumerState<Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<Shell> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  DateTime? _lastBack;

  /// Back from any tab returns to Home. On Home, a first back asks for
  /// another; a second one within two seconds closes the app.
  void _onBack() {
    final tab = ref.read(currentTabProvider);
    if (tab != AppTab.home) {
      ref.read(currentTabProvider.notifier).show(AppTab.home);
      return;
    }
    final now = DateTime.now();
    final last = _lastBack;
    if (last != null && now.difference(last) < const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBack = now;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(
        content: Text('Press back again to exit'),
        duration: Duration(seconds: 2),
      ));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the background: the visible tab refreshes.
    if (state == AppLifecycleState.resumed) {
      // Location may have been changed in Settings meanwhile.
      ref.invalidate(backgroundLocationAllowedProvider);
      _refresh(ref.read(currentTabProvider));
    }
  }

  Future<void> _refresh(AppTab tab) => switch (tab) {
        AppTab.home => HomeScreen.refresh(ref),
        AppTab.discover => DiscoverScreen.refresh(ref),
        AppTab.notifications => NotificationsScreen.refresh(ref),
        AppTab.profile => ProfileScreen.refresh(ref),
        // Nothing to reload; GPS follows the tab by itself.
        AppTab.record => Future.value(),
      };

  @override
  Widget build(BuildContext context) {
    final tab = ref.watch(currentTabProvider);
    // Record is the ride's own screen: no tab bar there (bike chooser,
    // live ride, post-ride); its pages carry a back button instead.
    final onRecord = tab == AppTab.record;
    // The live ride on its dark theme wants light status bar icons.
    final darkRide = onRecord && ref.watch(darkRideScreenProvider);
    // Every tab stays alive in the IndexedStack, and refreshes when it comes
    // on screen.
    ref.listen(currentTabProvider, (previous, next) {
      if (next != previous) _refresh(next);
    });
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: darkRide
          ? SystemUiOverlayStyle.light
              .copyWith(statusBarColor: Colors.transparent)
          : SystemUiOverlayStyle.dark
              .copyWith(statusBarColor: Colors.transparent),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _onBack();
        },
        child: Scaffold(
          backgroundColor: AppColors.background,
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              // The bar floats over the pages: they scroll on under it, and
              // know (as bottom padding) how much of the screen it covers.
              child: Stack(
                children: [
                  Positioned.fill(
                    child: MediaQuery(
                      data: MediaQuery.of(context).copyWith(
                        padding: MediaQuery.paddingOf(context).copyWith(
                            bottom: onRecord
                                ? MediaQuery.paddingOf(context).bottom
                                : ThrottleBottomNav.extent(context)),
                      ),
                      child: SafeArea(
                        bottom: false,
                        child: IndexedStack(
                          index: tab.index,
                          // In AppTab order.
                          children: const [
                            HomeScreen(),
                            DiscoverScreen(),
                            RecordScreen(),
                            NotificationsScreen(),
                            ProfileScreen(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (!onRecord)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: ThrottleBottomNav(
                        tab: tab,
                        onChanged: ref.read(currentTabProvider.notifier).show,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
