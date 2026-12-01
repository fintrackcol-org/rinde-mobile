import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rinde_mobile/core/config/app_config.dart';
import 'package:rinde_mobile/core/i18n/tr.dart';
import 'package:rinde_mobile/core/network/api_client.dart';
import 'package:rinde_mobile/core/network/api_exception.dart';
import 'package:rinde_mobile/core/network/session_holder.dart';
import 'package:rinde_mobile/core/storage/session_storage.dart';
import 'package:rinde_mobile/design/theme/rinde_theme.dart';
import 'package:rinde_mobile/design/widgets/rinde_button.dart';
import 'package:rinde_mobile/design/widgets/rinde_icon.dart';
import 'package:rinde_mobile/features/auth/data/auth_models.dart';
import 'package:rinde_mobile/features/movements/data/attachments_repository.dart';
import 'package:rinde_mobile/features/movements/presentation/widgets/attachments_panel.dart';

import '../../support/fake_http.dart';

/// Guarda lo que de verdad sale: el servidor espera el archivo crudo, no JSON.
class _Wire implements HttpClientAdapter {
  _Wire(this.reply);
  final ResponseBody Function(RequestOptions) reply;
  final sent = <(RequestOptions, List<int>)>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? stream, Future<void>? cancel) async {
    sent.add((
      options,
      [
        if (stream != null)
          for (final chunk in await stream.toList()) ...chunk,
      ],
    ));
    return reply(options);
  }

  @override
  void close({bool force = false}) {}
}

/// Repositorio en memoria que cuenta lo que se le pide.
class _Repo extends DemoAttachmentsRepository {
  _Repo({this.disabled = false});
  final bool disabled;
  final deleted = <String>[];

  @override
  Future<AttachmentList> list(String movementId) async {
    if (disabled) throw const ApiException(code: ApiCodes.featureDisabled, status: 403);
    return super.list(movementId);
  }

  @override
  Future<void> delete(String movementId, String attachmentId) async {
    deleted.add(attachmentId);
    await super.delete(movementId, attachmentId);
  }
}

Future<void> _pump(
  WidgetTester tester,
  AttachmentsRepository repo, {
  PickPhoto? pick,
  PickPdf? pdf,
  Widget child = const AttachmentsPanel(movementId: 'm1'),
}) async {
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [
        attachmentsRepositoryProvider.overrideWithValue(repo),
        if (pick != null) pickPhotoProvider.overrideWithValue(pick),
        if (pdf != null) pickPdfProvider.overrideWithValue(pdf),
      ],
      child: MaterialApp(
        theme: RindeTheme.light,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _photo = Uint8List.fromList(List.filled(2048, 7));

/// Empieza como un PDF de verdad («%PDF-»): así lo reconoce el servidor.
final _pdf = Uint8List.fromList([...'%PDF-1.7 '.codeUnits, ...List.filled(3000, 32)]);

/// Íconos de documento en pantalla: el de «Subir PDF» más uno por cada PDF de la lista.
Finder _fileIcons() => find.byWidgetPredicate((w) => w is RindeIcon && w.icon == RindeIcons.fileText);

void main() {
  group('API', () {
    late SessionHolder holder;

    setUp(() async {
      holder = SessionHolder(
        MemorySessionStorage(
          const Session(
            user: AuthUser(id: 'u1', email: 'ana@rinde.co', name: 'Ana'),
            accessToken: 'acceso',
            refreshToken: 'r',
          ),
        ),
      );
      await holder.load();
    });
    tearDown(() => holder.dispose());

    ApiAttachmentsRepository repo(_Wire wire) => ApiAttachmentsRepository(
      ApiClient(
        config: const AppConfig(apiBaseUrl: 'https://api-qa.ejemplo.test', environment: 'qa'),
        session: holder,
        adapter: wire,
      ),
    );

    test('sube el archivo crudo con el nombre codificado y lo lee de vuelta', () async {
      final wire = _Wire(
        (o) => jsonBody(201, {'id': 'a1', 'name': 'Café 1.jpg', 'type': 'image/jpeg', 'size': 3}),
      );
      final created = await repo(wire).upload('m 1', Uint8List.fromList([1, 2, 3]), 'Café 1.jpg');
      final (options, body) = wire.sent.single;
      expect((options.method, options.path), ('POST', '/transactions/m%201/attachments'));
      expect(options.headers['X-File-Name'], 'Caf%C3%A9%201.jpg');
      expect(options.headers['Authorization'], 'Bearer acceso');
      expect(body, [1, 2, 3]);
      expect((created.id, created.name, created.size), ('a1', 'Café 1.jpg', 3));
    });

    test('la lista trae los soportes y los topes; sin soportes activos llega FEATURE_DISABLED', () async {
      final list = await repo(
        _Wire(
          (o) => jsonBody(200, {
            'items': [
              {'id': 'a1', 'name': 'factura.pdf', 'type': 'application/pdf', 'size': 300000},
            ],
            'max': 3,
            'maxBytes': 5242880,
          }),
        ),
      ).list('m1');
      expect((list.items.single.type, list.max, list.maxBytes), ('application/pdf', 3, 5242880));
      await expectLater(
        repo(_Wire((o) => errorBody(403, 'FEATURE_DISABLED', 'No'))).list('m1'),
        throwsA(isA<ApiException>().having((e) => e.code, 'code', ApiCodes.featureDisabled)),
      );
    });
  });

  testWidgets('toma una foto, la muestra y la borra después de confirmar', (tester) async {
    final repo = _Repo();
    await _pump(tester, repo, pick: ({required camera}) async => (bytes: _photo, name: 'recibo.jpg'));
    expect(find.text('0 de 3'), findsOneWidget);
    await tester.tap(find.text('Tomar foto'));
    await tester.pumpAndSettle();
    expect(find.text('recibo.jpg'), findsOneWidget);
    expect(find.text('2 KB · Toca para verlo'), findsOneWidget);
    expect(find.text('1 de 3'), findsOneWidget);

    await tester.tap(find.byTooltip('Borrar recibo.jpg'));
    await tester.pumpAndSettle();
    expect(find.text('¿Borrar "recibo.jpg"?'), findsOneWidget);
    await tester.tap(find.text('Sí, borrar'));
    await tester.pumpAndSettle();
    expect(find.text('recibo.jpg'), findsNothing);
    expect(repo.deleted, hasLength(1));
  });

  testWidgets('con 3 soportes ya no ofrece subir; una foto de más de 5 MB no se sube', (tester) async {
    final repo = _Repo();
    for (var i = 0; i < 3; i++) {
      await repo.upload('m1', _photo, 'f$i.jpg');
    }
    await _pump(tester, repo);
    expect(find.text('3 de 3'), findsOneWidget);
    expect(find.text('Tomar foto'), findsNothing);
    expect(find.text('Subir PDF'), findsNothing);

    final small = _Repo();
    await _pump(
      tester,
      small,
      pick: ({required camera}) async => (bytes: Uint8List(5 * 1024 * 1024 + 1), name: 'grande.jpg'),
    );
    await tester.tap(find.text('Galería'));
    await tester.pumpAndSettle();
    expect(find.text('El archivo pesa más de 5 MB.'), findsOneWidget);
    expect((await small.list('m1')).items, isEmpty);
  });

  testWidgets('«Subir PDF» sube el archivo tal cual, llega como application/pdf y se ve como en la web', (
    tester,
  ) async {
    final repo = _Repo();
    await _pump(tester, repo, pdf: (_) async => (bytes: _pdf, name: 'factura.pdf'));
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Subir PDF'), findsOneWidget);
    semantics.dispose();
    expect(_fileIcons(), findsOneWidget);
    await tester.tap(find.text('Subir PDF'));
    await tester.pumpAndSettle();
    final created = (await repo.list('m1')).items.single;
    expect((created.name, created.type), ('factura.pdf', 'application/pdf'));
    expect(await repo.file('m1', created.id), _pdf, reason: 'el PDF no se comprime ni se cambia');
    expect(find.text('factura.pdf'), findsOneWidget);
    expect(find.text('3 KB · Toca para verlo'), findsOneWidget);
    expect(_fileIcons(), findsNWidgets(2), reason: 'la fila del PDF lleva el ícono de documento');
    expect(find.text('1 de 3'), findsOneWidget);
  });

  testWidgets('un PDF de más de 5 MB, uno que no es PDF o uno que no se pudo leer no se suben', (
    tester,
  ) async {
    Future<void> tryPdf(PickPdf pdf, String message) async {
      final repo = _Repo();
      await _pump(tester, repo, pdf: pdf);
      await tester.tap(find.text('Subir PDF'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect((await repo.list('m1')).items, isEmpty);
    }

    final big = Uint8List(5 * 1024 * 1024 + 1)..setAll(0, '%PDF-'.codeUnits);
    await tryPdf((_) async => (bytes: big, name: 'grande.pdf'), 'El archivo pesa más de 5 MB.');
    await tryPdf(
      (_) async => (bytes: _photo, name: 'falso.pdf'),
      'Solo se aceptan fotos (JPG, PNG, WebP) o PDF',
    );
    await tryPdf((_) async => throw Exception('sin acceso'), 'No pudimos leer el archivo.');
  });

  testWidgets('en el detalle, con el selector abierto no se abre otro ni sale un error falso', (
    tester,
  ) async {
    final repo = _Repo();
    final first = Completer<({Uint8List bytes, String name})?>();
    var calls = 0;
    await _pump(
      tester,
      repo,
      pdf: (_) async {
        // El selector de Android responde así si se abre mientras ya está abierto.
        if (++calls > 1) throw PlatformException(code: 'already_active');
        return first.future;
      },
    );
    await tester.tap(find.text('Subir PDF'));
    await tester.pump();
    await tester.tap(find.text('Subir PDF'));
    await tester.pump();
    first.complete((bytes: _pdf, name: 'factura.pdf'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.text('factura.pdf'), findsOneWidget);
    expect(find.text('No pudimos leer el archivo.'), findsNothing);
  });

  testWidgets('con el selector real: un PDF enorme no se lee y la copia de la caché se borra aunque falle', (
    tester,
  ) async {
    final original = FilePickerPlatform.instance;
    addTearDown(() => FilePickerPlatform.instance = original);
    for (final (size, message, reads) in [
      (300 * 1024 * 1024, 'El archivo pesa más de 5 MB.', 0),
      (3000, 'No pudimos leer el archivo.', 1),
    ]) {
      final file = _Picked(size);
      final picker = _Picker(file);
      FilePickerPlatform.instance = picker;
      final repo = _Repo();
      await _pump(tester, repo);
      await tester.tap(find.text('Subir PDF'));
      await tester.pumpAndSettle();
      expect(find.text(message), findsOneWidget);
      expect(file.reads, reads, reason: 'el tamaño se revisa antes de leerlo');
      expect(picker.cleared, 1, reason: 'la copia del soporte no se queda en la caché');
      expect((await repo.list('m1')).items, isEmpty);
    }
  });

  testWidgets('un PDF llamado «SCAN.PDF» se comparte con ese nombre, sin otro «.pdf»', (tester) async {
    const share = MethodChannel('dev.fluttercommunity.plus/share');
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    final temp = Directory.systemTemp.createTempSync('rinde-prueba-');
    final shared = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(paths, (_) async => temp.path);
    messenger.setMockMethodCallHandler(share, (call) async {
      shared.add(((call.arguments as Map)['paths'] as List).single as String);
      return 'dev.fluttercommunity.plus/share/success';
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(paths, null);
      messenger.setMockMethodCallHandler(share, null);
      temp.deleteSync(recursive: true);
    });
    final repo = _Repo();
    await repo.upload('m1', _pdf, 'SCAN.PDF');
    await _pump(tester, repo);
    // La carpeta y el archivo son E/S real: se esperan fuera del tiempo simulado, hasta que se borran.
    await tester.runAsync(() async {
      await tester.tap(find.text('SCAN.PDF'));
      for (var i = 0; i < 40 && (shared.isEmpty || File(shared.single).parent.existsSync()); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    });
    expect(shared.single, endsWith('${Platform.pathSeparator}SCAN.PDF'));
  });

  testWidgets('el tope de 3 cuenta fotos y PDF juntos', (tester) async {
    final repo = _Repo();
    for (var i = 0; i < 2; i++) {
      await repo.upload('m1', _photo, 'f$i.jpg');
    }
    await _pump(tester, repo, pdf: (_) async => (bytes: _pdf, name: 'factura.pdf'));
    await tester.tap(find.text('Subir PDF'));
    await tester.pumpAndSettle();
    expect(find.text('3 de 3'), findsOneWidget);
    expect(find.text('Subir PDF'), findsNothing);
    expect(find.text('Galería'), findsNothing);
  });

  testWidgets('al anotar: el PDF queda en la lista con su ícono (sin miniatura) y a los 3 ya no ofrece más', (
    tester,
  ) async {
    var files = <PendingFile>[];
    await _pump(
      tester,
      _Repo(),
      pdf: (_) async => (bytes: _pdf, name: 'factura.pdf'),
      child: StatefulBuilder(
        builder: (context, setState) =>
            AttachmentPicker(files: files, onChanged: (next) => setState(() => files = next)),
      ),
    );
    expect(find.text('Foto de la factura o PDF, hasta 3 y de 5 MB cada uno.'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('Subir PDF'));
      await tester.pumpAndSettle();
    }
    expect(files.map((f) => f.bytes), everyElement(_pdf));
    expect(find.text('factura.pdf'), findsNWidgets(3));
    expect(find.text('3 de 3'), findsOneWidget);
    expect(find.text('Subir PDF'), findsNothing);
    expect(find.byType(Image), findsNothing);
    expect(_fileIcons(), findsNWidgets(3));
  });

  // La fuente de las pruebas es más ancha que Inter Tight: aquí solo se mide que no se desborde.
  testWidgets('320 × 568 con letra al 130 %: los tres botones caben sin desbordes y con toque de 48', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final child in [
      // La tarjeta del detalle, con el margen de la pantalla.
      const AttachmentsPanel(movementId: 'm1', framed: true),
      AttachmentPicker(files: const [], onChanged: (_) {}),
    ]) {
      await _pump(
        tester,
        _Repo(),
        child: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      for (final label in ['Tomar foto', 'Galería', 'Subir PDF']) {
        final button = find.ancestor(of: find.text(label), matching: find.byType(RindeButton));
        expect(tester.getSize(button).height, greaterThanOrEqualTo(48), reason: label);
      }
    }
  });

  testWidgets('tocar una foto la abre a pantalla completa', (tester) async {
    final repo = _Repo();
    // Un PNG de 1×1 de verdad: la vista lo dibuja.
    final png = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ]);
    await repo.upload('m1', png, 'foto.png');
    await _pump(tester, repo);
    await tester.tap(find.text('foto.png'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets(
    'en una tarjeta angosta «Tomar foto» y «Galería» van uno debajo del otro, sin partir el texto',
    (tester) async {
      tester.view.physicalSize = const Size(300, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pump(tester, _Repo());
      final camera = tester.getTopLeft(find.text('Tomar foto'));
      final gallery = tester.getTopLeft(find.text('Galería'));
      expect(gallery.dy, greaterThan(camera.dy));
      expect(tester.getSize(find.text('Tomar foto')).height, lessThan(30), reason: 'un solo renglón');
    },
  );

  testWidgets('sin soportes activos no se muestra nada', (tester) async {
    await _pump(tester, _Repo(disabled: true));
    expect(find.text('Soportes'), findsNothing);
  });

  test('la foto de la cámara se llama por la hora; la de la galería, sin «scaled_»', () {
    final now = DateTime(2026, 11, 30, 13, 4, 7);
    expect(photoName('scaled_64c1b041-a71d.jpg', camera: true, now: now), 'foto-130407.jpg');
    // El selector de fotos de Android da un número: también se llama por la hora.
    expect(photoName('scaled_1000000033.jpg', camera: false, now: now), 'foto-130407.jpg');
    expect(photoName('recibo-taxi.jpg', camera: false, now: now), 'recibo-taxi.jpg');
  });

  test('subir al guardar: no lanza y nombra los que fallaron', () async {
    final repo = _FailingRepo();
    final result = await uploadPending(repo, 'm1', [
      (id: '1', bytes: _photo, name: 'bien.jpg'),
      (id: '2', bytes: _photo, name: 'mal.jpg'),
    ]);
    expect(result.uploaded, 1);
    expect(result.failed, ['mal.jpg']);
    const t = Tr('es', {});
    expect(attachedText((uploaded: 1, failed: const []), t), '1 soporte adjunto.');
    expect(
      attachedText(result, t),
      '1 soporte adjunto. No se subió "mal.jpg": adjúntalo desde el detalle del movimiento.',
    );
    expect(
      attachedText((uploaded: 0, failed: const ['a', 'b']), t),
      'No se subieron 2 soportes: adjúntalo desde el detalle del movimiento.',
    );
  });
}

/// El selector de documentos del sistema: entrega [file] y cuenta las veces que limpia su caché.
class _Picker extends FilePickerPlatform {
  _Picker(this.file);
  final PlatformFile file;
  var cleared = 0;

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => file;

  @override
  Future<void> clearTemporaryFiles() async => cleared++;
}

/// Un PDF elegido que dice su tamaño sin leerse (como en Android) y que no se puede leer.
final class _Picked extends PlatformFile {
  _Picked(this.size);
  final int size;
  var reads = 0;

  @override
  String get name => 'escaneo.pdf';
  @override
  Uri get uri => Uri.file('escaneo.pdf');
  @override
  get xFile => throw UnimplementedError();
  @override
  int? lengthSync() => size;
  @override
  Future<int?> length() async => size;
  @override
  Future<Uint8List> readAsBytes() async {
    reads++;
    throw const FileSystemException('sin acceso');
  }

  @override
  Stream<Uint8List> readAsByteStream() => throw UnimplementedError();
}

class _FailingRepo extends DemoAttachmentsRepository {
  @override
  Future<Attachment> upload(String movementId, Uint8List bytes, String name) async {
    if (name == 'mal.jpg') throw const ApiException(code: ApiCodes.network);
    return super.upload(movementId, bytes, name);
  }
}
