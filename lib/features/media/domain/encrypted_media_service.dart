/// Phase 4 encrypted media/voice attachment contract.
abstract class EncryptedMediaService {
  Future<UploadedAttachment> encryptAndUpload({
    required String conversationId,
    required String localPath,
    required String mimeType,
  });
}

class UploadedAttachment {
  const UploadedAttachment({
    required this.storagePath,
    required this.encryptedFileKey,
    required this.fileNonce,
    required this.mimeType,
    required this.sizeBytes,
  });

  final String storagePath;
  final String encryptedFileKey;
  final String fileNonce;
  final String mimeType;
  final int sizeBytes;
}
