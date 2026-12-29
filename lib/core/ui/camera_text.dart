import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Kamera tylna gotowa do czytania tekstu z podglądu.
Future<CameraController> openTextCamera(
  void Function(CameraImage) onFrame,
) async {
  final all = await availableCameras();
  final back = all.firstWhere(
    (c) => c.lensDirection == CameraLensDirection.back,
    orElse: () => all.first,
  );
  final c = CameraController(
    back,
    ResolutionPreset.veryHigh,
    enableAudio: false,
    imageFormatGroup: ImageFormatGroup.nv21,
  );
  await c.initialize();
  await c.startImageStream(onFrame);
  return c;
}

/// Klatka dla rozpoznawania; [size] to jej wymiary po obróceniu do pionu.
({InputImage input, Size size})? cameraText(
  CameraController c,
  CameraImage image,
) {
  final turned = switch (c.value.deviceOrientation) {
    DeviceOrientation.portraitUp => 0,
    DeviceOrientation.landscapeLeft => 90,
    DeviceOrientation.portraitDown => 180,
    DeviceOrientation.landscapeRight => 270,
  };
  final degrees = (c.description.sensorOrientation - turned + 360) % 360;
  final rotation = InputImageRotationValue.fromRawValue(degrees);
  if (rotation == null) return null;
  final plane = image.planes.first;
  final w = image.width.toDouble(), h = image.height.toDouble();
  return (
    input: InputImage.fromBytes(
      bytes: plane.bytes,
      metadata: InputImageMetadata(
        size: Size(w, h),
        rotation: rotation,
        format: InputImageFormat.nv21,
        bytesPerRow: plane.bytesPerRow,
      ),
    ),
    size: degrees % 180 == 0 ? Size(w, h) : Size(h, w),
  );
}
