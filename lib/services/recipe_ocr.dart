import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class RecipeOcr {
  static String formatRecognizedBlocks(Iterable<String> blocks) {
    final cleanedBlocks = blocks
        .map(
          (block) => block
              .replaceAll('\r\n', '\n')
              .replaceAll('\r', '\n')
              .split('\n')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .join('\n'),
        )
        .where((block) => block.isNotEmpty)
        .toList();

    return cleanedBlocks.join('\n\n');
  }

  static String appendDescription(String existing, String scanned) {
    final trimmedExisting = existing.trimRight();
    final trimmedScanned = scanned.trim();
    if (trimmedScanned.isEmpty) return existing;
    if (trimmedExisting.isEmpty) return trimmedScanned;
    return '$trimmedExisting\n\n$trimmedScanned';
  }

  static Future<String> recognizeFromFile(String imagePath) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final recognizedText = await recognizer.processImage(inputImage);
      return formatRecognizedBlocks(
        recognizedText.blocks.map((block) => block.text),
      );
    } finally {
      await recognizer.close();
    }
  }
}
