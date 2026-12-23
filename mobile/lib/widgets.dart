import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'models.dart';

/* ---------- Couleurs et thème ---------- */

const kGreen = Color(0xFF1F5C3A);
const kGreenLight = Color(0xFF4C8F6A);
const kCream = Color(0xFFFBF6EE);
const kTerracotta = Color(0xFFC96F3B);
const kGold = Color(0xFFE0A526);
const kPlum = Color(0xFF8A4B8F);
const kInk = Color(0xFF2B241D);
const kMuted = Color(0xFF7A6F63);
const kLine = Color(0xFFE7DCCB);

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kGreen, brightness: Brightness.light).copyWith(
    primary: kGreen,
    secondary: kTerracotta,
    surface: Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kCream,
    appBarTheme: const AppBarTheme(
      backgroundColor: kCream,
      foregroundColor: kGreen,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardTheme(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: kLine)),
      margin: EdgeInsets.zero,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kLine)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kLine)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: kGreen, width: 1.5)),
      labelStyle: const TextStyle(color: kMuted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kGreen,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: kGreen,
        side: const BorderSide(color: kLine),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(foregroundColor: kGreen)),
    dialogTheme: DialogTheme(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: kInk,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  );
}

void showToast(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(content: Text(message), duration: const Duration(milliseconds: 2800)));
}

/* ---------- Avatar ---------- */

class Avatar extends StatelessWidget {
  final Person? person;
  final double size;
  const Avatar({super.key, required this.person, this.size = 44});

  @override
  Widget build(BuildContext context) {
    final p = person;
    final colors = p?.gender == 'F' ? const [kPlum, kTerracotta] : const [kGreen, kGreenLight];
    Widget fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Text(
        p?.initials ?? '?',
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.38),
      ),
    );
    final bytes = (p != null && p.photo.startsWith('data:')) ? dataUrlToBytes(p.photo) : null;
    if (bytes != null) {
      return ClipOval(
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => fallback,
        ),
      );
    }
    return fallback;
  }
}

class PersonChip extends StatelessWidget {
  final Person person;
  final VoidCallback? onTap;
  const PersonChip({super.key, required this.person, this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kLine),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Avatar(person: person, size: 26),
            const SizedBox(width: 6),
            Text(person.fullName, style: const TextStyle(fontSize: 13, color: kInk)),
          ],
        ),
      ),
    );
  }
}

/* ---------- Champ de date ---------- */

class DateField extends StatelessWidget {
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? hint;
  const DateField({super.key, required this.label, required this.value, required this.onChanged, this.hint});

  Future<void> _pick(BuildContext context) async {
    final initial = parseIsoDate(value) ?? DateTime(1990, 1, 1);
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1800),
      lastDate: DateTime(now.year + 1),
      helpText: label,
      cancelText: 'Annuler',
      confirmText: 'Choisir',
    );
    if (picked != null) onChanged(toIsoDate(picked));
  }

  @override
  Widget build(BuildContext context) {
    final has = value != null && value!.isNotEmpty;
    return InkWell(
      onTap: () => _pick(context),
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: has
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Effacer la date',
                  onPressed: () => onChanged(''),
                )
              : const Icon(Icons.calendar_today, size: 18),
        ),
        child: Text(
          has ? fmtDateLong(value) : (hint ?? 'Choisir une date'),
          style: TextStyle(color: has ? kInk : kMuted, fontSize: 15),
        ),
      ),
    );
  }
}

class EmptyCard extends StatelessWidget {
  final String icon;
  final String title;
  final String text;
  final Widget? action;
  const EmptyCard({super.key, required this.icon, required this.title, required this.text, this.action});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(icon, style: const TextStyle(fontSize: 42)),
                const SizedBox(height: 8),
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: kInk), textAlign: TextAlign.center),
                const SizedBox(height: 6),
                Text(text, style: const TextStyle(color: kMuted, height: 1.4), textAlign: TextAlign.center),
                if (action != null) ...[const SizedBox(height: 14), action!],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Convertit une image en mémoire ou renvoie null (pour éviter les erreurs).
Uint8List? safeBytes(Uint8List? b) => (b != null && b.isNotEmpty) ? b : null;
