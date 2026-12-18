import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'config/agency_config.dart';
import 'config/app_config.dart';
import 'engines/dashboard_auditor.dart';
import 'providers/auth_provider.dart';
import 'providers/campaign_provider.dart';
import 'providers/client_provider.dart';
import 'providers/creator_provider.dart';
import 'providers/dashboard_provider.dart';
import 'providers/lead_provider.dart';
import 'providers/project_provider.dart';
import 'providers/proposal_provider.dart';
import 'router/app_router.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load dual-tier configuration (private local config with demo fallback)
  await AppConfig.load();

  final fbOptions = AppConfig.firebaseOptions;
  final hasRealFirebaseConfig =
      !fbOptions.apiKey.contains('DEMO') && fbOptions.apiKey != 'YOUR_API_KEY';

  if (hasRealFirebaseConfig) {
    try {
      await Firebase.initializeApp(options: fbOptions);
    } catch (e) {
      debugPrint(
        '⚠️ Firebase init note: $e\n'
        'App is operating in ${AppConfig.isDemoMode ? "DEMO" : "LOCAL"} mode.',
      );
    }
  } else {
    debugPrint(
      'ℹ️ Placeholder Firebase config detected. Running in offline DEMO mode.',
    );
  }

  // Initialize Auth Provider outside so we can safely pass it to the router
  final authProvider = AppAuthProvider();

  runApp(
    MultiProvider(
      providers: [
        // ─── AUTHENTICATION PROVIDER INJECTION ───
        ChangeNotifierProvider.value(value: authProvider),
        ChangeNotifierProxyProvider<AppAuthProvider, CampaignProvider>(
          create: (_) => CampaignProvider(autoStart: false),
          lazy: false,
          update: (_, auth, prov) =>
              prov!
                ..syncAuth(!AgencyConfig.loginRequired || auth.isAuthenticated),
        ),
        ChangeNotifierProxyProvider<AppAuthProvider, CreatorProvider>(
          create: (_) => CreatorProvider(autoStart: false),
          lazy: false,
          update: (_, auth, prov) =>
              prov!
                ..syncAuth(!AgencyConfig.loginRequired || auth.isAuthenticated),
        ),
        ChangeNotifierProxyProvider<AppAuthProvider, ClientProvider>(
          create: (_) => ClientProvider(autoStart: false),
          lazy: false,
          update: (_, auth, prov) =>
              prov!
                ..syncAuth(!AgencyConfig.loginRequired || auth.isAuthenticated),
        ),
        ChangeNotifierProxyProvider<AppAuthProvider, ProjectProvider>(
          create: (_) => ProjectProvider(autoStart: false),
          lazy: false,
          update: (_, auth, prov) =>
              prov!
                ..syncAuth(!AgencyConfig.loginRequired || auth.isAuthenticated),
        ),
        ChangeNotifierProxyProvider<AppAuthProvider, LeadProvider>(
          create: (_) => LeadProvider(autoStart: false),
          lazy: false,
          update: (_, auth, prov) =>
              prov!
                ..syncAuth(!AgencyConfig.loginRequired || auth.isAuthenticated),
        ),
        ChangeNotifierProxyProvider<AppAuthProvider, ProposalProvider>(
          create: (_) => ProposalProvider(autoStart: false),
          lazy: false,
          update: (_, auth, prov) =>
              prov!
                ..syncAuth(!AgencyConfig.loginRequired || auth.isAuthenticated),
        ),

        // ─── CACHED DASHBOARD PROVIDER ───
        ChangeNotifierProxyProvider3<
          ProjectProvider,
          CampaignProvider,
          CreatorProvider,
          DashboardProvider
        >(
          create: (_) => DashboardProvider(),
          update: (context, projProv, campProv, creatProv, dashProv) {
            return dashProv!..updateData(
              projects: projProv.projects,
              campaigns: campProv.campaigns,
              creators: creatProv.creators,
            );
          },
        ),

        // ─── READ-ONLY DASHBOARD AUDITOR EXTENSION ───
        ProxyProvider<DashboardProvider, DashboardAuditor?>(
          update: (context, dashProv, previousAuditor) => dashProv.auditor,
        ),
      ],
      child: CreatorOpsApp(authProvider: authProvider),
    ),
  );
}

class CreatorOpsApp extends StatelessWidget {
  final AppAuthProvider authProvider;

  const CreatorOpsApp({super.key, required this.authProvider});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: authProvider,
      builder: (context, _) {
        if (AgencyConfig.loginRequired && !authProvider.isInitialized) {
          return const MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              backgroundColor: Color(0xFFF0F2FF), // AppTheme.backgroundLight
              body: Center(
                child: CircularProgressIndicator(
                  valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF6C63FF)),
                ),
              ),
            ),
          );
        }

        return MaterialApp.router(
          title: AgencyConfig.portalTitle,
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          routerConfig: AppRouter.createRouter(authProvider),
        );
      },
    );
  }
}
