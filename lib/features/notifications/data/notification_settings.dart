import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:url_launcher/url_launcher.dart';

/// Lo atiende MainActivity.kt.
const notificationSettingsChannel = MethodChannel('rinde/ajustes');

/// Abre los ajustes de Rinde en el teléfono: en Android, los de sus avisos; en iPhone, los de la app.
Future<void> openNotificationSettings() => defaultTargetPlatform == TargetPlatform.iOS
    ? launchUrl(Uri.parse('app-settings:'), mode: LaunchMode.externalApplication)
    : notificationSettingsChannel.invokeMethod<void>('avisos');
