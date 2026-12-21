import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as imaging;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'api.dart';
import 'meal_editor.dart';
import 'nutrition_ui.dart';

Uint8List normalizeMealPhoto(Uint8List bytes) {
  if (bytes.length > 32 * 1024 * 1024) {
    throw const FormatException('照片过大，请选择较小的照片');
  }
  final decoded = imaging.decodeImage(bytes);
  if (decoded == null) throw const FormatException('请使用 JPG、PNG 或 WebP 照片');
  if (decoded.width * decoded.height > 40000000) {
    throw const FormatException('照片分辨率过高，请降低分辨率后重试');
  }
  var image = imaging.bakeOrientation(decoded);
  if (image.width > 1600 || image.height > 1600) {
    image = imaging.copyResize(image,
        width: image.width >= image.height ? 1600 : null,
        height: image.height > image.width ? 1600 : null);
  }
  return Uint8List.fromList(imaging.encodeJpg(image, quality: 85));
}

class RecordEntryScreen extends StatefulWidget {
  final Api api;
  final DateTime day;
  final bool openCameraOnStart;
  const RecordEntryScreen(
      {super.key,
      required this.api,
      required this.day,
      this.openCameraOnStart = true});
  @override
  State<RecordEntryScreen> createState() => _RecordEntryScreenState();
}

class _RecordEntryScreenState extends State<RecordEntryScreen>
    with WidgetsBindingObserver {
  final picker = ImagePicker();
  final description = TextEditingController();
  CameraController? camera;
  bool cameraMode = true,
      busy = false,
      initializing = false,
      external = false,
      foreground = true,
      closing = false;
  int cameraEpoch = 0;
  String? error, cameraError;
  String? busyLabel;
  Map<String, dynamic>? manualDraft,
      photoDraft,
      textDraft,
      photoResult,
      textResult;
  bool get cameraWanted =>
      mounted &&
      !closing &&
      foreground &&
      cameraMode &&
      !busy &&
      !external &&
      widget.openCameraOnStart;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final lost = await picker.retrieveLostData();
        if (mounted && !lost.isEmpty && lost.files?.isNotEmpty == true) {
          await _photo(lost.files!.first);
          return;
        }
      } catch (_) {}
    }
    if (mounted) await _startCamera();
  }

  Future<void> _releaseCamera({bool notify = true}) async {
    cameraEpoch++;
    final previous = camera;
    camera = null;
    if (notify && mounted && !closing) setState(() {});
    try {
      await previous?.dispose();
    } catch (_) {}
  }

  Future<void> _startCamera() async {
    if (!cameraWanted || initializing || camera != null) return;
    initializing = true;
    final epoch = ++cameraEpoch;
    CameraController? next;
    if (mounted) setState(() => cameraError = null);
    try {
      final available = await availableCameras();
      if (!cameraWanted || epoch != cameraEpoch) return;
      if (available.isEmpty) throw const FormatException('设备没有可用相机，请选图或手动输入');
      final rear =
          available.where((c) => c.lensDirection == CameraLensDirection.back);
      next = CameraController(
          rear.isEmpty ? available.first : rear.first, ResolutionPreset.high,
          enableAudio: false);
      await next.initialize();
      if (!cameraWanted || epoch != cameraEpoch) {
        await next.dispose();
        return;
      }
      setState(() => camera = next);
    } catch (e) {
      try {
        await next?.dispose();
      } catch (_) {}
      if (mounted && !closing && epoch == cameraEpoch) {
        setState(() => cameraError = e is CameraException
            ? '无法启用相机，请检查相机权限；仍可选图或输入。'
            : e is FormatException
                ? e.message.toString()
                : '相机暂不可用，可重试或选择图片。');
      }
    } finally {
      initializing = false;
      if (mounted && !closing) setState(() {});
      if (cameraWanted &&
          camera == null &&
          cameraError == null &&
          epoch != cameraEpoch) {
        unawaited(_startCamera());
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) {
      unawaited(_startCamera());
    } else {
      unawaited(_releaseCamera());
    }
  }

  @override
  void dispose() {
    closing = true;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_releaseCamera(notify: false));
    description.dispose();
    super.dispose();
  }

  Future<void> switchMode(bool useCamera) async {
    if (busy) return;
    setState(() => cameraMode = useCamera);
    if (useCamera) {
      await _startCamera();
    } else {
      await _releaseCamera();
    }
  }

  Future<void> _editor(String mode, {Map<String, dynamic>? result}) async {
    external = true;
    await _releaseCamera();
    if (!mounted) return;
    final draft = mode == 'manual'
        ? manualDraft
        : mode == 'photo'
            ? photoDraft
            : textDraft;
    final saved = await Navigator.push<Map<String, dynamic>>(
        context,
        MaterialPageRoute(
            builder: (_) => MealEditor(
                api: widget.api,
                day: widget.day,
                analysis: result,
                draft: draft,
                onDraftChanged: (value) {
                  if (mode == 'manual') {
                    manualDraft = value;
                  } else if (mode == 'photo') {
                    photoDraft = value;
                  } else {
                    textDraft = value;
                  }
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !closing) setState(() {});
                  });
                })));
    external = false;
    if (!mounted) return;
    if (saved != null) {
      closing = true;
      Navigator.pop(context, saved);
      return;
    }
    setState(() {});
    if (!busy) await _startCamera();
  }

  Future<bool> _adopt(String mode, Map<String, dynamic> result) async {
    final existing = mode == 'photo' ? photoDraft : textDraft;
    if (existing != null) {
      final accepted = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('采用新的估算结果？'),
                  content: const Text('将替换此方式上次未保存的食品修改。'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('保留原草稿')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('采用新结果'))
                  ]));
      if (accepted != true || !mounted) return false;
    }
    if (mode == 'photo') {
      photoResult = result;
      photoDraft = null;
    } else {
      textResult = result;
      textDraft = null;
    }
    return true;
  }

  Future<void> _photo(XFile file) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
      busyLabel = '正在读取照片…';
    });
    external = true;
    await _releaseCamera();
    try {
      final bytes = await compute(normalizeMealPhoto, await file.readAsBytes());
      if (!mounted) return;
      setState(() => busyLabel = '正在识别中…');
      final result = await widget.api.analyze(bytes, 'meal.jpg');
      if (!mounted) return;
      setState(() => busyLabel = null);
      if (await _adopt('photo', result) && mounted) {
        await _editor('photo', result: result);
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => error = e is FormatException
              ? e.message.toString()
              : e.toString(),
        );
      }
    } finally {
      external = false;
      if (mounted) {
        setState(_clearBusy);
        await _startCamera();
      }
    }
  }

  Future<void> album() async {
    if (busy) return;
    external = true;
    await _releaseCamera();
    try {
      final file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (file != null && mounted) await _photo(file);
    } catch (e) {
      if (mounted) setState(() => error = '无法读取相册：$e');
    } finally {
      external = false;
      if (mounted) await _startCamera();
    }
  }

  Future<void> capture() async {
    final current = camera;
    if (busy || current == null || !current.value.isInitialized) return;
    setState(() {
      busy = true;
      busyLabel = '正在拍摄…';
      error = null;
    });
    try {
      final file = await current.takePicture();
      if (!mounted) return;
      setState(() => busy = false);
      await _photo(file);
    } catch (_) {
      if (mounted) {
        setState(() {
          _clearBusy();
          error = '拍摄未完成，请重试或选择相册图片';
        });
      }
    }
  }

  Future<void> estimate() async {
    final text = description.text.trim();
    if (text.isEmpty) {
      setState(() => error = '请先描述这一餐，或选择逐项填写');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
      busyLabel = '正在估算食物与份量…';
    });
    try {
      final result = await widget.api.estimateText(text);
      if (!mounted) return;
      setState(() => busyLabel = null);
      if (await _adopt('text', result) && mounted) {
        await _editor('text', result: result);
      }
    } catch (e) {
      if (mounted) setState(() => error = e.toString());
    } finally {
      if (mounted) setState(_clearBusy);
    }
  }

  void _clearBusy() {
    busy = false;
    busyLabel = null;
  }

  Widget progressStatus(String label) => Center(
    child: Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ExcludeSemantics(
              child: SizedBox.square(
                dimension: 34,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: accent,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('添加记录')),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          children: [
            Text(
              dayKey(widget.day),
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  cameraMode
                      ? FilledButton(
                          onPressed: busy ? null : () => switchMode(true),
                          child: const Text('相机'),
                        )
                      : OutlinedButton(
                          onPressed: busy ? null : () => switchMode(true),
                          child: const Text('相机'),
                        ),
                  const SizedBox(width: 12),
                  !cameraMode
                      ? FilledButton(
                          onPressed: busy ? null : () => switchMode(false),
                          child: const Text('输入'),
                        )
                      : OutlinedButton(
                          onPressed: busy ? null : () => switchMode(false),
                          child: const Text('输入'),
                        ),
                ],
              ),
            ),
            if (cameraMode) ...[
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: ColoredBox(
                    color: const Color(0xffe9e3d8),
                    child: busyLabel != null
                        ? progressStatus(busyLabel!)
                        : camera != null && camera!.value.isInitialized
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              Center(child: CameraPreview(camera!)),
                              IgnorePointer(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: Colors.white54,
                                        width: 2,
                                      ),
                                      borderRadius: BorderRadius.circular(24),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.camera_alt_outlined,
                                    size: 44,
                                    color: accent,
                                  ),
                                  const SizedBox(height: 16),
                                  Text(
                                    cameraError ??
                                        (initializing
                                            ? '正在启用相机…'
                                            : '相机尚未启用，可选图或切换输入'),
                                    textAlign: TextAlign.center,
                                  ),
                                  if (!initializing)
                                    TextButton(
                                      onPressed: busy ? null : _startCamera,
                                      child: const Text('重试相机'),
                                    ),
                                ],
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              if (photoResult != null)
                TextButton(
                  onPressed: busy
                      ? null
                      : () => _editor('photo', result: photoResult),
                  child: const Text('继续上次照片的确认与修改'),
                ),
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: busy ? null : () => Navigator.pop(context),
                      child: const Text('取消'),
                    ),
                    SizedBox(
                      width: 64,
                      height: 64,
                      child: FilledButton(
                        onPressed: busy || camera == null ? null : capture,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                        ),
                        child: const Icon(Icons.camera_alt, size: 28),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : album,
                      icon: const Icon(Icons.photo_outlined),
                      label: const Text('相册'),
                    ),
                  ],
                ),
              ),
            ] else
              Expanded(
                child: busyLabel != null
                    ? progressStatus(busyLabel!)
                    : ListView(
                        children: [
                          const SizedBox(height: 10),
                          const Text(
                            '用一句话描述这一餐',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '可以写克数、数量或份量。AI 估算后，你仍可逐项修改。',
                            style: TextStyle(fontSize: 13, color: Colors.grey),
                          ),
                          const SizedBox(height: 20),
                          TextField(
                            controller: description,
                            enabled: !busy,
                            minLines: 4,
                            maxLines: 7,
                            maxLength: 1000,
                            decoration: const InputDecoration(
                              hintText: '例如：150克米饭、一个鸡腿、半碗青菜',
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: busy ? null : estimate,
                            child: const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text('AI 估算后确认'),
                            ),
                          ),
                          if (textResult != null)
                            TextButton(
                              onPressed: busy
                                  ? null
                                  : () => _editor('text', result: textResult),
                              child: const Text('继续上次文字估算的确认与修改'),
                            ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24),
                            child: Divider(),
                          ),
                          OutlinedButton.icon(
                            onPressed: busy ? null : () => _editor('manual'),
                            icon: const Icon(Icons.edit_outlined),
                            label: Text(
                              manualDraft == null ? '逐项手动填写' : '继续手动填写草稿',
                            ),
                          ),
                        ],
                      ),
              ),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  error!,
                  style: const TextStyle(color: Colors.red, fontSize: 13),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
