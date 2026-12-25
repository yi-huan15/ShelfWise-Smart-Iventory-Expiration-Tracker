import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'services/api_client.dart';
import 'services/auth_service.dart';
import 'services/facility_repository.dart';
import 'services/local_db.dart';
import 'services/notification_service.dart';
import 'services/product_repository.dart';
import 'utils/net.dart';
import 'viewmodels/auth_viewmodel.dart';
import 'viewmodels/facility_viewmodel.dart';
import 'viewmodels/inventory_viewmodel.dart';
import 'viewmodels/settings_viewmodel.dart';
import 'views/auth_page.dart';
import 'views/home_shell.dart';
import 'services/store_repository.dart';
import 'viewmodels/store_viewmodel.dart';
import 'viewmodels/nav_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // --- dependency wiring (services -> view-models) ---
  final auth = AuthService();
  final api = ApiClient(auth);
  final notif = NotificationService();
  await notif.init();
  final settings = SettingsViewModel();
  await settings.load();

  final authVm = AuthViewModel(auth);
  await authVm.init();
  final inventoryVm = InventoryViewModel(ProductRepository(api, LocalDb.instance), notif, settings);
  final facilityVm = FacilityViewModel(FacilityRepository(api, LocalDb.instance));
  final storeVm = StoreViewModel(StoreRepository(api), auth);

  api.onSessionExpired = () => authVm.logout();
  authVm.onLoggedOut = () {
    inventoryVm.clearAll();
    storeVm.clear();
  };

  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider(create: (_) => NavState()),
      ChangeNotifierProvider.value(value: storeVm),
      ChangeNotifierProvider.value(value: authVm),
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: inventoryVm),
      ChangeNotifierProvider.value(value: facilityVm),
    ],
    child: const ShelfWiseApp(),
  ));
}

class ShelfWiseApp extends StatelessWidget {
  const ShelfWiseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ShelfWise',
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messengerKey,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF2E7D5B)),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      home: Consumer<AuthViewModel>(
        builder: (_, auth, __) {
          switch (auth.status) {
            case AuthStatus.unknown:
              return const Scaffold(body: Center(child: CircularProgressIndicator()));
            case AuthStatus.unauthenticated:
              return const AuthPage();
            case AuthStatus.authenticated:
              return const HomeShell();
          }
        },
      ),
    );
  }
}
