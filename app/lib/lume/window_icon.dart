import 'dart:ffi' hide Size;
import 'dart:io';
import 'dart:ui';
import 'package:budget/widgets/centaventoLogo.dart';
import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

int _generation = 0;
final _owned = <int, int>{};

int _runnerWindow() => using((arena) {
      final name =
          'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16(allocator: arena);
      final owner = arena<Uint32>();
      var hwnd = 0;
      while ((hwnd = FindWindowEx(0, hwnd, name, nullptr)) != 0) {
        GetWindowThreadProcessId(hwnd, owner);
        if (owner.value == pid) return hwnd;
      }
      return 0;
    });

/// Only change our runner's icons. Installed shortcuts keep the bundled .ico.
Future<void> updateWindowIcon(Color color) async {
  if (!Platform.isWindows) return;
  final generation = ++_generation;
  final hwnd = _runnerWindow();
  if (hwnd == 0) return;
  for (final (role, size) in [(ICON_SMALL, 32), (ICON_BIG, 64)]) {
    final recorder = PictureRecorder();
    CentaventoMark(color).paint(Canvas(recorder), Size.square(size.toDouble()));
    final picture = recorder.endRecording();
    final image = await picture.toImage(size, size);
    picture.dispose();
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    image.dispose();
    if (bytes == null || generation != _generation || hwnd != _runnerWindow())
      return;
    using((arena) {
      final data = arena<Uint8>(bytes.lengthInBytes);
      data.asTypedList(bytes.lengthInBytes).setAll(0,
          bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes));
      final icon = CreateIconFromResourceEx(
          data, bytes.lengthInBytes, 1, 0x00030000, size, size, 0);
      if (icon == 0) return;
      SendMessage(hwnd, WM_SETICON, role, icon);
      final previous = _owned[role];
      _owned[role] = icon;
      if (previous != null) DestroyIcon(previous);
    });
  }
}
