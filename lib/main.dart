import 'dart:async' show unawaited;
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show kReleaseMode;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/error_screens.dart';
import 'core/analytics/analytics.dart';
import 'core/config/app_config.dart';
import 'core/i18n/tr.dart';
import 'core/purchases/purchases_starter.dart';
import 'core/region/region.dart';
import 'core/region/region_provider.dart';
import 'features/entry/application/first_open.dart';
import 'features/home/application/home_providers.dart';
import 'features/notifications/data/push_messaging.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Publicada: «Algo salió mal» donde una pantalla se rompa, no la caja gris (en depuración, la roja).
  if (kReleaseMode) ErrorWidget.builder = (_) => const BuildErrorView();
  // Antes de dibujar: traducciones y la región guardada (o la que sugieren los idiomas del sistema),
  // para abrir con el idioma y el formato de dinero correctos. También si los montos van ocultos:
  // así ninguna cifra alcanza a verse antes de saberlo. A la par arranca Firebase (avisos push): sin
  // google-services.json quedan apagados y la app sigue igual. También las compras (RevenueCat): sin
  // REVENUECAT_API_KEY quedan apagadas. Recién instalada, se borra lo que un invitado anterior dejó en el
  // llavero (iPhone), y lo que se respondió sin cuenta hace más de 30 días.
  final translations = await Translations.load(rootBundle);
  final (saved, hidden, theme, push, _, _) = await (
    RegionStore().read(),
    const HiddenAmountsStore().read(),
    ThemeStore().read(),
    FirebasePushMessaging.start(),
    startPurchases(AppConfig.fromEnvironment()),
    forgetGuestAfterReinstall().then((_) => forgetOldGuestDraft()),
  ).wait;
  // Reportes de fallos (Crashlytics), si Firebase arrancó: solo la versión publicada envía, para que las
  // pruebas no ensucien el tablero. Van el error, la pila y el modelo del teléfono; nada de la cuenta.
  if (Firebase.apps.isNotEmpty) {
    final crashlytics = FirebaseCrashlytics.instance;
    unawaited(crashlytics.setCrashlyticsCollectionEnabled(kReleaseMode));
    if (kReleaseMode) {
      FlutterError.onError = crashlytics.recordFlutterFatalError;
      PlatformDispatcher.instance.onError = (error, stack) {
        crashlytics.recordError(error, stack, fatal: true);
        return true;
      };
    }
  }
  // Analítica (E0-9): arranca apagada y solo la enciende el permiso leído del servidor.
  final analytics = startAnalytics(AppConfig.fromEnvironment());
  final locales = PlatformDispatcher.instance.locales;
  // Sin región guardada (como la web): país sugerido y el idioma del sistema si la app lo tiene.
  final systemLanguage = locales.isEmpty ? 'es' : locales.first.languageCode;
  final region =
      saved ??
      // Como la web: hasta que la cuenta diga otra cosa los montos son en pesos. El país del teléfono
      // solo se sugiere en la bienvenida: tomar su moneda aquí pintaría pesos como dólares.
      kDefaultRegion.copyLanguage(isAppLanguage(systemLanguage) ? systemLanguage : 'es');
  runApp(
    ProviderScope(
      // Sin reintentos automáticos: Riverpod repetiría cada carga fallida hasta 10 veces en silencio
      // (unos 38 s con la rueda girando). Aquí un fallo se muestra y la persona decide reintentar.
      retry: (_, _) => null,
      overrides: [
        translationsProvider.overrideWithValue(translations),
        initialRegionProvider.overrideWithValue(region),
        initialHiddenAmountsProvider.overrideWithValue(hidden),
        initialThemeModeProvider.overrideWithValue(theme),
        pushMessagingProvider.overrideWithValue(push),
        analyticsProvider.overrideWithValue(analytics),
      ],
      child: const RindeApp(),
    ),
  );
}
