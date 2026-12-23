import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';

import 'models.dart';

/* ================= Photo ================= */

Future<String?> pickPhotoDataUrl() async {
  final picker = ImagePicker();
  final XFile? file = await picker.pickImage(
    source: ImageSource.gallery,
    maxWidth: 480,
    maxHeight: 480,
    imageQuality: 80,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  var mime = file.mimeType ?? '';
  if (!mime.startsWith('image/')) {
    final n = file.name.toLowerCase();
    if (n.endsWith('.png')) {
      mime = 'image/png';
    } else if (n.endsWith('.webp')) {
      mime = 'image/webp';
    } else {
      mime = 'image/jpeg';
    }
  }
  return 'data:$mime;base64,${base64Encode(bytes)}';
}

/* ================= Voix (enregistrement en WAV) ================= */

/// Enregistre la voix au format WAV (PCM 16 bits, 16 kHz, mono) avec le
/// micro. Fonctionne sur téléphone et sur le web.
class VoiceRecorder {
  final AudioRecorder _rec = AudioRecorder();
  StreamSubscription<Uint8List>? _sub;
  final BytesBuilder _pcm = BytesBuilder(copy: false);
  bool recording = false;
  static const int sampleRate = 16000;

  Future<bool> start() async {
    if (recording) return true;
    try {
      if (!await _rec.hasPermission()) return false;
      _pcm.clear();
      final stream = await _rec.startStream(const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: sampleRate,
        numChannels: 1,
      ));
      _sub = stream.listen((data) => _pcm.add(data));
      recording = true;
      return true;
    } catch (_) {
      recording = false;
      return false;
    }
  }

  /// Arrête l'enregistrement et renvoie l'audio en data URL WAV, ou null.
  Future<String?> stopAsDataUrl() async {
    if (!recording) return null;
    recording = false;
    try {
      await _rec.stop();
    } catch (_) {
      // ignore
    }
    await _sub?.cancel();
    _sub = null;
    final pcm = _pcm.takeBytes();
    if (pcm.isEmpty) return null;
    final wav = wavFromPcm16(pcm, sampleRate);
    return 'data:audio/wav;base64,${base64Encode(wav)}';
  }

  Future<void> cancel() async {
    if (recording) {
      recording = false;
      try {
        await _rec.stop();
      } catch (_) {}
      await _sub?.cancel();
      _sub = null;
    }
    try {
      await _rec.dispose();
    } catch (_) {}
  }
}

/// Ajoute l'en-tête RIFF/WAVE à des échantillons PCM 16 bits mono.
Uint8List wavFromPcm16(Uint8List pcm, int sampleRate) {
  final n = pcm.length;
  final out = Uint8List(44 + n);
  final bd = ByteData.view(out.buffer);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      out[offset + i] = s.codeUnitAt(i);
    }
  }

  ascii(0, 'RIFF');
  bd.setUint32(4, 36 + n, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  bd.setUint32(16, 16, Endian.little);
  bd.setUint16(20, 1, Endian.little); // PCM
  bd.setUint16(22, 1, Endian.little); // mono
  bd.setUint32(24, sampleRate, Endian.little);
  bd.setUint32(28, sampleRate * 2, Endian.little); // octets par seconde
  bd.setUint16(32, 2, Endian.little); // alignement
  bd.setUint16(34, 16, Endian.little); // bits
  ascii(36, 'data');
  bd.setUint32(40, n, Endian.little);
  out.setRange(44, 44 + n, pcm);
  return out;
}

/* ================= Export / import ================= */

Future<void> exportJson(TreeState state) async {
  final data = const JsonEncoder.withIndent('  ').convert(state.toJson());
  final name = 'racines-sauvegarde-${toIsoDate(DateTime.now())}';
  await FileSaver.instance.saveFile(
    name: name,
    bytes: Uint8List.fromList(utf8.encode(data)),
    ext: 'json',
    mimeType: MimeType.json,
  );
}

/// Ouvre un fichier de sauvegarde JSON. Renvoie l'arbre, ou null si annulé.
Future<TreeState?> importJson() async {
  final res = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: const ['json'],
    withData: true,
  );
  if (res == null || res.files.isEmpty) return null;
  final f = res.files.first;
  final bytes = f.bytes;
  if (bytes == null) throw const FormatException('Fichier illisible.');
  final parsed = jsonDecode(utf8.decode(bytes));
  if (parsed is! Map || parsed['persons'] is! List) {
    throw const FormatException('Ce fichier n\'est pas une sauvegarde Racines valide.');
  }
  return TreeState.fromJson(Map<String, dynamic>.from(parsed));
}

/// Construit et enregistre un ZIP avec arbre.json, photos/, voix/ et lisez-moi.txt.
Future<String> exportZip(TreeState state) async {
  if (state.persons.isEmpty) {
    throw StateError("L'arbre est vide : ajoutez d'abord une personne.");
  }
  final archive = Archive();
  final fichiers = <ArchiveFile>[];
  final personnes = <Map<String, dynamic>>[];
  var nbPhotos = 0;
  var nbVoix = 0;
  final date = toIsoDate(DateTime.now());

  for (final p in state.persons) {
    final out = p.toJson();
    final base = '${slugify(p.fullName).isEmpty ? 'personne' : slugify(p.fullName)}-${p.id}';
    if (p.photo.startsWith('data:')) {
      final bytes = dataUrlToBytes(p.photo);
      if (bytes != null) {
        final mime = dataUrlMime(p.photo) ?? 'image/jpeg';
        final name = 'photos/$base.${extByMime[mime] ?? 'jpg'}';
        fichiers.add(ArchiveFile.bytes(name, bytes));
        out['photo'] = name;
        nbPhotos++;
      }
    }
    if (p.audio.startsWith('data:')) {
      final bytes = dataUrlToBytes(p.audio);
      if (bytes != null) {
        final mime = dataUrlMime(p.audio) ?? 'audio/wav';
        final name = 'voix/$base.${extByMime[mime] ?? 'wav'}';
        fichiers.add(ArchiveFile.bytes(name, bytes));
        out['audio'] = name;
        nbVoix++;
      }
    }
    personnes.add(out);
  }

  final arbre = {
    'application': 'Racines',
    'famille': state.familyName,
    'exporteLe': date,
    'personnes': personnes,
    'liens': state.unions.map((u) => u.toJson()).toList(),
  };
  archive.add(ArchiveFile.string('arbre.json', const JsonEncoder.withIndent('  ').convert(arbre)));
  for (final f in fichiers) {
    archive.add(f);
  }
  final readme = [
    "Racines - export de l'arbre familial",
    'Famille : ${state.familyName.isEmpty ? '(non renseignee)' : state.familyName}',
    'Date : $date',
    '',
    'Contenu du fichier ZIP :',
    '- arbre.json : personnes, dates, lieux, histoires et liens.',
    '  Dans les liens, a et b sont les identifiants de deux personnes',
    '  (union, avec la date et le lieu du mariage).',
    '  Le champ photo donne le chemin de la photo dans photos/.',
    '  Le champ audio donne le chemin de la voix dans voix/.',
    '- photos/ : une photo par personne ($nbPhotos).',
    '- voix/ : un enregistrement de voix par personne ($nbVoix).',
    '',
    'Le fichier ZIP ne se reimporte pas dans Racines :',
    'pour une sauvegarde reimportable, utilisez "Exporter mes donnees".',
    '',
  ].join('\n');
  archive.add(ArchiveFile.string('lisez-moi.txt', readme));

  final bytes = ZipEncoder().encodeBytes(archive);
  await FileSaver.instance.saveFile(
    name: 'racines-arbre-$date',
    bytes: bytes,
    ext: 'zip',
    mimeType: MimeType.zip,
  );
  final plurP = state.persons.length > 1 ? 's' : '';
  final plurL = state.unions.length > 1 ? 's' : '';
  final plurPh = nbPhotos > 1 ? 's' : '';
  return '${state.persons.length} personne$plurP, ${state.unions.length} lien$plurL, $nbPhotos photo$plurPh, $nbVoix voix';
}
