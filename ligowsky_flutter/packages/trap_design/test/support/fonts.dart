import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the bundled Inter and Bebas Neue files, so widget tests measure text with the real fonts instead of the
/// test font (whose glyphs are all one em wide). [fontsFolder] is `fonts` from this package's folder.
Future<void> loadDesignFonts({String fontsFolder = 'fonts'}) async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader('packages/trap_design/$name');
    for (final file in files) {
      loader.addFont(File('$fontsFolder/$file').readAsBytes().then((bytes) => ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }

  await family('Inter', ['Inter_400Regular.ttf', 'Inter_500Medium.ttf', 'Inter_600SemiBold.ttf']);
  await family('BebasNeue', ['BebasNeue_400Regular.ttf']);
}
