import 'package:flutter/material.dart';

import '../countries.dart';
import '../theme.dart';
import 'country_flag.dart';
import 'ui.dart';

/// The phone's region ("US"), as a first guess at the rider's country.
String? deviceCountry() {
  final code = WidgetsBinding.instance.platformDispatcher.locale.countryCode
      ?.toUpperCase();
  return countries.containsKey(code) ? code : null;
}

/// A searchable list of countries; the code picked, or null.
Future<String?> showCountryPicker(BuildContext context, {String? selected}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CountrySheet(selected: selected),
    );

class _CountrySheet extends StatefulWidget {
  const _CountrySheet({this.selected});

  final String? selected;

  @override
  State<_CountrySheet> createState() => _CountrySheetState();
}

class _CountrySheetState extends State<_CountrySheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final list = countries.entries
        .where((e) =>
            q.isEmpty ||
            e.value.toLowerCase().contains(q) ||
            e.key.toLowerCase() == q)
        .toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Your country', style: displayStyle(size: 22)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              autofocus: false,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search countries',
                prefixIcon: const Icon(Icons.search, size: 20),
                filled: true,
                fillColor: AppColors.secondary,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.builder(
              itemCount: list.length,
              padding: EdgeInsets.only(
                  bottom: MediaQuery.paddingOf(context).bottom +
                      MediaQuery.viewInsetsOf(context).bottom +
                      12),
              itemBuilder: (context, i) {
                final e = list[i];
                final on = e.key == widget.selected;
                return ListTile(
                  key: ValueKey(e.key),
                  leading: CountryFlag(e.key, size: 26),
                  title: Text(e.value,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
                  trailing: on
                      ? const Icon(Icons.check, color: AppColors.primary)
                      : null,
                  onTap: () => Navigator.of(context).pop(e.key),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The field on onboarding: the country picked (flag and name), or a
/// prompt to pick one; tap to choose.
class CountryField extends StatelessWidget {
  const CountryField({
    super.key,
    required this.country,
    required this.onChanged,
    this.enabled = true,
    this.soft = false,
  });

  /// The sign-up look: a sentence-case label instead of the mono caps one.
  final bool soft;

  final String? country;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final name = countryName(country);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: !enabled
          ? null
          : () async {
              final picked =
                  await showCountryPicker(context, selected: country);
              if (picked != null) onChanged(picked);
            },
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            soft
                ? const Text('Country', style: softFieldLabel)
                : const LabelMono('Country'),
            const SizedBox(height: 8),
            Row(
              children: [
                if (name != null)
                  CountryFlag(country, size: 22)
                else
                  const Icon(Icons.public,
                      size: 22, color: AppColors.mutedForeground),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(name ?? 'Choose your country',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: name != null
                              ? AppColors.foreground
                              : AppColors.mutedForeground
                                  .withValues(alpha: 0.7))),
                ),
                const Icon(Icons.expand_more, color: AppColors.mutedForeground),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
