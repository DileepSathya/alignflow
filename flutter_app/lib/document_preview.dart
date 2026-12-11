import 'error_notifications.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:video_player/video_player.dart';
import 'preview_video_source.dart';

class DocumentPreview extends StatefulWidget {
  const DocumentPreview(
      {super.key,
      required this.name,
      required this.load,
      required this.onDownload});
  final String name;
  final Future<Uint8List> Function() load;
  final VoidCallback onDownload;
  @override
  State<DocumentPreview> createState() => _DocumentPreviewState();
}

class _DocumentPreviewState extends State<DocumentPreview> {
  Uint8List? bytes;
  String? _error;
  String? get error => _error;
  set error(String? value) {
    _error = value;
    if (value != null) ErrorNotifications.show(value);
  }

  VideoPlayerController? video;
  PdfControllerPinch? pdf;
  PreviewVideoSource? source;
  late Future<void> loading;
  @override
  void initState() {
    super.initState();
    loading = load();
  }

  Future<void> load() async {
    try {
      final data = await widget.load();
      if (!mounted) return;
      final ext = widget.name.split('.').last.toLowerCase();
      if (['mp4', 'mov', 'webm'].contains(ext)) {
        source = PreviewVideoSource(data, widget.name);
        final controller = await source!.controller();
        video = controller;
        await controller.initialize();
        controller.addListener(() {
          if (mounted && controller.value.hasError && error == null) {
            setState(() => error =
                'Video playback unavailable. Download to use a compatible player.');
          }
        });
        if (!mounted) return;
      }
      if (ext == 'pdf') {
        pdf = PdfControllerPinch(document: PdfDocument.openData(data));
      }
      if (mounted) setState(() => bytes = data);
    } catch (e) {
      if (mounted) {
        setState(() => error =
            'Preview unavailable. Download the file to open it in a compatible viewer.');
      }
    }
  }

  @override
  void dispose() {
    loading.then((_) async {
      pdf?.dispose();
      await video?.dispose();
      await source?.dispose();
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = widget.name.split('.').last.toLowerCase();
    Widget body;
    if (error != null) {
      body = Center(child: const SizedBox.shrink());
    } else if (bytes == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (video != null) {
      body = Column(children: [
        Expanded(
            child: Center(
                child: AspectRatio(
                    aspectRatio: video!.value.aspectRatio,
                    child: VideoPlayer(video!)))),
        VideoProgressIndicator(video!, allowScrubbing: true),
        IconButton(
            tooltip: video!.value.isPlaying ? 'Pause' : 'Play',
            onPressed: () async {
              video!.value.isPlaying
                  ? await video!.pause()
                  : await video!.play();
              if (mounted) setState(() {});
            },
            icon: Icon(video!.value.isPlaying ? Icons.pause : Icons.play_arrow))
      ]);
    } else if (ext == 'pdf') {
      body = PdfViewPinch(
          controller: pdf!,
          onDocumentError: (_) {
            if (mounted) {
              setState(() =>
                  error = 'Unable to preview PDF. Download to open this file.');
            }
          });
    } else if (['png', 'jpg', 'jpeg'].contains(ext)) {
      body = InteractiveViewer(
          child: Center(
              child: Image.memory(bytes!,
                  errorBuilder: (_, __, ___) => const Text(
                      'Image unavailable. Download to open this file.'))));
    } else {
      body = const Center(
          child: Text('Download this file to open it in a compatible viewer.'));
    }
    return Dialog(
        child: SizedBox(
            width: 900,
            height: 650,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(children: [
                  Row(children: [
                    Expanded(
                        child: Text(widget.name,
                            maxLines: 2, overflow: TextOverflow.ellipsis)),
                    IconButton(
                        tooltip: 'Download file',
                        onPressed: widget.onDownload,
                        icon: const Icon(Icons.download)),
                    IconButton(
                        tooltip: 'Close preview',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close))
                  ]),
                  Expanded(child: body)
                ]))));
  }
}
