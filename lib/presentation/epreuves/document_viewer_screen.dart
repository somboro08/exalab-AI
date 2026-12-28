// ============================================================
// presentation/epreuves/document_viewer_screen.dart
// ============================================================
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_pdfview/flutter_pdfview.dart';
import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/constants/app_colors.dart';
import '../../data/models/models.dart';

class DocumentViewerScreen extends StatefulWidget {
  final EpreuveModel epreuve;
  final bool showCorrige;

  const DocumentViewerScreen({
    super.key,
    required this.epreuve,
    this.showCorrige = false,
  });

  @override
  State<DocumentViewerScreen> createState() => _DocumentViewerScreenState();
}

class _DocumentViewerScreenState extends State<DocumentViewerScreen> {
  bool _showingCorrige = false;
  String? _localPath;
  bool _isLoading = true;
  bool _isDownloading = false;
  double _downloadProgress = 0;
  int _currentPage = 0;
  int _totalPages = 0;
  String? _error;
  PDFViewController? _pdfController;

  @override
  void initState() {
    super.initState();
    _showingCorrige = widget.showCorrige;
    _loadPdf();
  }

  String? get _currentUrl =>
      _showingCorrige ? widget.epreuve.corrigeUrl : widget.epreuve.fileUrl;

  Future<void> _loadPdf() async {
    if (_currentUrl == null) {
      setState(() { _error = 'Fichier non disponible'; _isLoading = false; });
      return;
    }
    setState(() { _isLoading = true; _error = null; });

    try {
      final dir = await getTemporaryDirectory();
      final filename = _currentUrl!.split('/').last.split('?').first;
      final file = File('${dir.path}/$filename');

      if (!file.existsSync()) {
        // Download the file
        await Dio().download(
          _currentUrl!,
          file.path,
          onReceiveProgress: (received, total) {
            if (total > 0) {
              setState(() => _downloadProgress = received / total);
            }
          },
        );
      }

      setState(() { _localPath = file.path; _isLoading = false; });
    } catch (e) {
      setState(() { _error = 'Impossible de charger le fichier'; _isLoading = false; });
    }
  }

  Future<void> _downloadToDevice() async {
    if (_currentUrl == null) return;

    final status = await Permission.storage.request();
    if (!status.isGranted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Permission de stockage requise')),
        );
      }
      return;
    }

    setState(() { _isDownloading = true; _downloadProgress = 0; });

    try {
      final dir = await getExternalStorageDirectory();
      final filename = _currentUrl!.split('/').last.split('?').first;
      final savePath = '${dir?.path ?? '/storage/emulated/0/Download'}/$filename';

      await Dio().download(
        _currentUrl!,
        savePath,
        onReceiveProgress: (received, total) {
          if (total > 0) setState(() => _downloadProgress = received / total);
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(children: [
              const Icon(Icons.check_circle, color: Colors.white, size: 18),
              const SizedBox(width: 10),
              const Text('Fichier téléchargé !'),
              const Spacer(),
              TextButton(
                onPressed: () => OpenFilex.open(savePath),
                child: const Text('OUVRIR', style: TextStyle(color: Colors.white)),
              ),
            ]),
            backgroundColor: AppColors.primary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Erreur lors du téléchargement')),
        );
      }
    } finally {
      setState(() => _isDownloading = false);
    }
  }

  void _switchDocument(bool corrige) {
    if (_showingCorrige == corrige) return;
    setState(() {
      _showingCorrige = corrige;
      _localPath = null;
    });
    _loadPdf();
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.epreuve;
    return Scaffold(
      backgroundColor: AppColors.grey900,
      appBar: AppBar(
        backgroundColor: AppColors.grey900,
        foregroundColor: Colors.white,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            _showingCorrige ? 'Corrigé — ${e.matiere}' : e.titre,
            style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600),
            maxLines: 1, overflow: TextOverflow.ellipsis,
          ),
          Text(
            '${e.classe} · ${e.anneeScolaire} · S${e.semestre}D${e.numDevoir}',
            style: const TextStyle(color: Colors.white60, fontSize: 11),
          ),
        ]),
        actions: [
          if (_isDownloading)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 20, height: 20,
                  child: CircularProgressIndicator(
                    value: _downloadProgress,
                    strokeWidth: 2,
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.download_rounded, color: Colors.white),
              onPressed: _downloadToDevice,
              tooltip: 'Télécharger',
            ),
        ],
      ),
      body: Column(children: [
        // Switch épreuve/corrigé
        if (e.hasCorrige)
          Container(
            color: AppColors.grey800,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              Expanded(child: _SwitchBtn(
                label: 'Épreuve',
                selected: !_showingCorrige,
                onTap: () => _switchDocument(false),
              )),
              const SizedBox(width: 8),
              Expanded(child: _SwitchBtn(
                label: 'Corrigé ✓',
                selected: _showingCorrige,
                onTap: () => _switchDocument(true),
              )),
            ]),
          ),

        // PDF viewer or loading
        Expanded(child: _buildContent()),

        // Page indicator
        if (_totalPages > 0 && !_isLoading)
          Container(
            color: AppColors.grey800,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(
                icon: const Icon(Icons.chevron_left, color: Colors.white),
                onPressed: _currentPage > 0
                    ? () => _pdfController?.setPage(_currentPage - 1)
                    : null,
              ),
              Text(
                'Page ${_currentPage + 1} / $_totalPages',
                style: const TextStyle(color: Colors.white70, fontSize: 13),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right, color: Colors.white),
                onPressed: _currentPage < _totalPages - 1
                    ? () => _pdfController?.setPage(_currentPage + 1)
                    : null,
              ),
            ]),
          ),
      ]),
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        CircularProgressIndicator(
          value: _downloadProgress > 0 ? _downloadProgress : null,
          valueColor: const AlwaysStoppedAnimation(AppColors.primaryLight),
        ),
        const SizedBox(height: 16),
        Text(
          _downloadProgress > 0
              ? 'Chargement ${(_downloadProgress * 100).toStringAsFixed(0)}%'
              : 'Chargement du document...',
          style: const TextStyle(color: Colors.white60, fontSize: 13),
        ),
      ]));
    }

    if (_error != null) {
      return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.error_outline, size: 48, color: Colors.white38),
        const SizedBox(height: 16),
        Text(_error!, style: const TextStyle(color: Colors.white60)),
        const SizedBox(height: 16),
        ElevatedButton(onPressed: _loadPdf, child: const Text('Réessayer')),
      ]));
    }

    if (_localPath == null) return const SizedBox();

    return PDFView(
      filePath: _localPath!,
      enableSwipe: true,
      swipeHorizontal: false,
      autoSpacing: true,
      pageFling: true,
      pageSnap: true,
      defaultPage: 0,
      fitPolicy: FitPolicy.BOTH,
      preventLinkNavigation: false,
      onRender: (pages) => setState(() => _totalPages = pages ?? 0),
      onError: (e) => setState(() => _error = e.toString()),
      onPageError: (page, e) {},
      onViewCreated: (controller) => _pdfController = controller,
      onPageChanged: (page, total) => setState(() {
        _currentPage = page ?? 0;
        _totalPages = total ?? 0;
      }),
    );
  }
}

class _SwitchBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SwitchBtn({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.primary : Colors.white24,
          ),
        ),
        child: Center(
          child: Text(label, style: TextStyle(
            color: selected ? Colors.white : Colors.white60,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            fontSize: 13,
          )),
        ),
      ),
    );
  }
}
