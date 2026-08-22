import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/shared/app_notifications.dart';
import 'router/app_router.dart';

class PopulationWorkbenchApp extends ConsumerWidget {
  const PopulationWorkbenchApp({super.key});

  static const _ledgerGreen = Color(0xFF24513F);
  static const _paperWhite = Color(0xFFF6F8F5);
  static const _ink = Color(0xFF1C2520);
  static const _mutedInk = Color(0xFF56635B);
  static const _rule = Color(0xFFD5DCD6);
  static const _signalBlue = Color(0xFF3F6D78);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final colorScheme =
        ColorScheme.fromSeed(
          seedColor: _ledgerGreen,
          brightness: Brightness.light,
        ).copyWith(
          primary: _ledgerGreen,
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFDCE9E1),
          onPrimaryContainer: const Color(0xFF15382A),
          secondary: _signalBlue,
          onSecondary: Colors.white,
          secondaryContainer: const Color(0xFFDCE8EB),
          onSecondaryContainer: const Color(0xFF233F47),
          surface: _paperWhite,
          surfaceDim: const Color(0xFFE1E5E1),
          surfaceBright: const Color(0xFFFCFDFC),
          surfaceContainerLowest: Colors.white,
          surfaceContainerLow: const Color(0xFFFAFBF9),
          surfaceContainer: const Color(0xFFF1F3F0),
          surfaceContainerHigh: const Color(0xFFECEFED),
          surfaceContainerHighest: const Color(0xFFE5E9E5),
          onSurface: _ink,
          onSurfaceVariant: _mutedInk,
          outline: const Color(0xFF8B978F),
          outlineVariant: _rule,
          error: const Color(0xFFA94438),
        );
    final baseTextTheme = ThemeData.light().textTheme.apply(
      bodyColor: _ink,
      displayColor: _ink,
      fontFamily: 'PingFang SC',
      fontFamilyFallback: const [
        'Microsoft YaHei',
        'Noto Sans CJK SC',
        'Arial',
      ],
    );

    return MaterialApp.router(
      title: '乡镇人口信息管理平台',
      debugShowCheckedModeBanner: false,
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('zh', 'CN')],
      theme: ThemeData(
        colorScheme: colorScheme,
        useMaterial3: true,
        scaffoldBackgroundColor: _paperWhite,
        fontFamily: 'PingFang SC',
        fontFamilyFallback: const [
          'Microsoft YaHei',
          'Noto Sans CJK SC',
          'Arial',
        ],
        textTheme: baseTextTheme.copyWith(
          headlineSmall: baseTextTheme.headlineSmall?.copyWith(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          titleMedium: baseTextTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          labelLarge: baseTextTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          bodySmall: baseTextTheme.bodySmall?.copyWith(
            color: _mutedInk,
            letterSpacing: 0,
          ),
        ),
        cardTheme: const CardThemeData(
          color: Color(0xFFFFFFFF),
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: _rule),
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: _rule,
          thickness: 1,
          space: 1,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: const Color(0xFFFCFDFC),
          surfaceTintColor: Colors.transparent,
          shadowColor: const Color(0x3D0F1A13),
          elevation: 16,
          iconColor: _ledgerGreen,
          titleTextStyle: baseTextTheme.titleLarge?.copyWith(
            color: _ink,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          contentTextStyle: baseTextTheme.bodyMedium?.copyWith(
            color: _mutedInk,
            letterSpacing: 0,
          ),
          shape: const RoundedRectangleBorder(
            side: BorderSide(color: _rule),
            borderRadius: BorderRadius.all(Radius.circular(10)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFFFFFF),
          labelStyle: baseTextTheme.bodyMedium?.copyWith(color: _mutedInk),
          floatingLabelStyle: baseTextTheme.bodyMedium?.copyWith(
            color: _ledgerGreen,
            fontWeight: FontWeight.w600,
          ),
          prefixIconColor: _mutedInk,
          suffixIconColor: _mutedInk,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _rule),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _rule),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(8),
            borderSide: const BorderSide(color: _ledgerGreen, width: 1.4),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
        ),
        dataTableTheme: DataTableThemeData(
          headingRowColor: WidgetStateProperty.all(const Color(0xFFEDF3EF)),
          headingTextStyle: baseTextTheme.labelMedium?.copyWith(
            color: _ledgerGreen,
            fontWeight: FontWeight.w700,
          ),
          dataTextStyle: baseTextTheme.bodyMedium,
          dividerThickness: 0.8,
          horizontalMargin: 16,
          columnSpacing: 26,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: _ledgerGreen,
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0xFFE2E6E2),
            disabledForegroundColor: const Color(0xFF98A19B),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: _ledgerGreen,
            side: const BorderSide(color: _rule),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: _ledgerGreen),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: const Color(0xFFF1F3F0),
          selectedColor: const Color(0xFFDCE9E1),
          side: const BorderSide(color: _rule),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        visualDensity: VisualDensity.compact,
      ),
      routerConfig: router,
      builder: (context, child) =>
          AppNotificationHost(child: child ?? const SizedBox.shrink()),
    );
  }
}
