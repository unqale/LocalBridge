import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';

import 'studio.dart';

class ThemeDesigner extends StatelessWidget {
  const ThemeDesigner({
    super.key,
    required this.seed,
    required this.turkish,
    required this.saved,
    required this.onSave,
    required this.onDelete,
  });
  final Studio seed;
  final List<Studio> saved;
  final bool turkish;
  final ValueChanged<Studio> onSave;
  final VoidCallback onDelete;
  String tr(String a, String b) => turkish ? a : b;

  Future<void> edit(
    BuildContext context, {
    bool file = false,
    bool paste = false,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      Studio current = seed;
      if (file || paste) {
        String? source;
        if (file) {
          final files = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: ['json'],
          );
          if (files.isEmpty) return;
          final bytes = <int>[];
          await for (final chunk in files.first.readAsByteStream()) {
            if (bytes.length + chunk.length > 16384) {
              throw const FormatException();
            }
            bytes.addAll(chunk);
          }
          source = utf8.decode(bytes);
        } else {
          source = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
        }
        if (source == null || source.length > 16384) {
          throw const FormatException();
        }
        final data = jsonDecode(source);
        if (data is! Map) throw const FormatException();
        final theme = data['theme'];
        if (theme is Map && theme['tokens'] is Map) {
          current = Studio.custom({
            ...theme['tokens'] as Map,
            'name': theme['name'],
          });
        } else {
          current = Studio.custom(data);
        }
      }
      if (!context.mounted) return;
      final result = await showDialog<Studio>(
        context: context,
        builder: (_) => _Editor(initial: current, tr: tr, saved: saved),
      );
      if (result != null && context.mounted) onSave(result);
    } catch (_) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              tr(
                'Tema okunamadı. JSON ve renkleri kontrol et.',
                'Cannot read theme. Check the JSON and colors.',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Theme Studio',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilledButton.tonalIcon(
              onPressed: () => edit(context),
              icon: const Icon(Icons.tune, size: 17),
              label: Text(tr('Düzenle', 'Customize')),
            ),
            OutlinedButton(
              onPressed: () => edit(context, file: true),
              child: Text(tr('JSON içe aktar', 'Import JSON')),
            ),
            OutlinedButton(
              onPressed: () => edit(context, paste: true),
              child: Text(tr('Yapıştır', 'Paste')),
            ),
            OutlinedButton(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: jsonEncode(seed.toJson())),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(tr('JSON kopyalandı', 'JSON copied')),
                    ),
                  );
                }
              },
              child: Text(tr('JSON kopyala', 'Copy JSON')),
            ),
            if (saved.contains(seed))
              IconButton(
                tooltip: tr('Temayı sil', 'Delete theme'),
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: Text(tr('Temayı sil?', 'Delete theme?')),
                      content: Text(seed.label),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: Text(tr('İptal', 'Cancel')),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(c, true),
                          child: Text(tr('Sil', 'Delete')),
                        ),
                      ],
                    ),
                  );
                  if (yes == true && context.mounted) onDelete();
                },
              ),
          ],
        ),
      ],
    ),
  );
}

class _Editor extends StatefulWidget {
  const _Editor({required this.initial, required this.tr, required this.saved});
  final Studio initial;
  final List<Studio> saved;
  final String Function(String, String) tr;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final data = widget.initial.toJson();
  late final tr = widget.tr;
  @override
  void initState() {
    super.initState();
    if (!widget.saved.contains(widget.initial)) {
      data['name'] = "${tr('Kişisel', 'Personal')} · ${widget.initial.label}";
    }
    if (widget.initial.band == null) data['effect'] = Studio.classic.name;
    data['band'] ??= '#676F88';
  }

  @override
  Widget build(BuildContext context) {
    Studio? result;
    try {
      result = Studio.custom(data);
    } on FormatException {
      result = null;
    }
    final value = result;
    final replace = widget.saved.any((v) => v.name == value?.name);
    final full = !replace && widget.saved.length >= 24;
    Widget input(String key, String title) => TextFormField(
      key: ValueKey(key == 'name' ? key : '$key-${data['effect']}'),
      initialValue: data[key],
      maxLength: key == 'name' ? 32 : 7,
      decoration: InputDecoration(labelText: title, counterText: ''),
      onChanged: (v) => setState(() => data[key] = v),
    );
    Widget slider(String key, String title, double min, double max) => Row(
      children: [
        Text(title),
        Expanded(
          child: Slider(
            min: min,
            max: max,
            value: data[key],
            onChanged: (v) => setState(() => data[key] = v),
          ),
        ),
        Text((data[key] as double).toStringAsFixed(2)),
      ],
    );
    return AlertDialog(
      title: const Text('Theme Studio'),
      content: SizedBox(
        width: 410,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 104,
                width: double.infinity,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      StudioBackground(
                        theme: value ?? widget.initial,
                        animate: true,
                      ),
                      if (value != null)
                        Center(
                          child: Text(
                            value.label,
                            style: TextStyle(
                              color: value.ink,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              input('name', tr('Ad', 'Name')),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: input('bg', tr('Zemin', 'Base'))),
                  const SizedBox(width: 8),
                  Expanded(child: input('accent', tr('Vurgu', 'Accent'))),
                ],
              ),
              DropdownButton<String>(
                isExpanded: true,
                value: data['effect'],
                items: [
                  DropdownMenuItem(
                    value: Studio.classic.name,
                    child: Text(tr('Sabit', 'Static')),
                  ),
                  for (final v in Studio.values.where((v) => v.band != null))
                    DropdownMenuItem(value: v.name, child: Text(v.label)),
                ],
                onChanged: (id) => setState(() {
                  final v = Studio.values.firstWhere((v) => v.name == id);
                  data['effect'] = id;
                  if (v.band != null) {
                    data['band'] = Studio.hex(v.band!);
                    if (v.light != (value ?? widget.initial).light) {
                      data['bg'] = Studio.hex(v.base);
                      data['accent'] = Studio.hex(v.tint);
                    }
                  }
                }),
              ),
              if (data['effect'] != Studio.classic.name) ...[
                TextFormField(
                  key: ValueKey(data['effect']),
                  initialValue: data['band'],
                  maxLength: 7,
                  decoration: InputDecoration(
                    labelText: tr('Işık', 'Light'),
                    counterText: '',
                  ),
                  onChanged: (v) => setState(() => data['band'] = v),
                ),
                slider('speed', tr('Hız', 'Speed'), .25, 2),
                slider('strength', tr('Yoğunluk', 'Intensity'), .1, .5),
              ],
              if (value == null)
                Text(
                  tr(
                    'Ad ve #RRGGBB renklerini kontrol et. Pearl açık, diğer efektler koyu zemin ister.',
                    'Check name and #RRGGBB colors. Pearl needs a light base, other effects a dark base.',
                  ),
                ),
              if (full)
                Text(
                  tr('24 tema sınırına ulaştın.', '24 theme limit reached.'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(tr('İptal', 'Cancel')),
        ),
        FilledButton(
          onPressed: value == null || full
              ? null
              : () => Navigator.pop(context, value),
          child: Text(
            replace ? tr('Üzerine yaz', 'Replace') : tr('Kaydet', 'Save'),
          ),
        ),
      ],
    );
  }
}
