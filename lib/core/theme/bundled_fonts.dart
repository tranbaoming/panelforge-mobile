import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

void configureBundledFonts() {
  GoogleFonts.config.allowRuntimeFetching = false;

  LicenseRegistry.addLicense(() async* {
    const fontFamilies = {
      'inter': 'Inter',
      'jetbrainsmono': 'JetBrains Mono',
    };
    for (final family in fontFamilies.entries) {
      final license = await rootBundle.loadString(
        'assets/fonts/${family.key}/OFL.txt',
      );
      yield LicenseEntryWithLineBreaks([family.value], license);
    }
  });
}
