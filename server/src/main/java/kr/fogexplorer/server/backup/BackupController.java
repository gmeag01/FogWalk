package kr.fogexplorer.server.backup;

import jakarta.servlet.http.HttpServletRequest;
import java.io.IOException;
import java.util.List;
import java.util.Map;
import kr.fogexplorer.server.auth.AuthInterceptor;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/backups")
class BackupController {

  private static final MediaType GZIP = MediaType.parseMediaType("application/gzip");

  private final BackupService service;

  BackupController(BackupService service) {
    this.service = service;
  }

  @PostMapping
  ResponseEntity<BackupResponse> upload(
      @RequestAttribute(AuthInterceptor.USER_ID) long userId, HttpServletRequest req)
      throws IOException {
    // 본문 전체를 먼저 받지 않고 상한 + 1바이트까지만 읽는다
    if (req.getContentLengthLong() > BackupService.MAX_UPLOAD_BYTES) {
      throw BackupService.tooLarge();
    }
    byte[] body = req.getInputStream().readNBytes(BackupService.MAX_UPLOAD_BYTES + 1);
    if (body.length > BackupService.MAX_UPLOAD_BYTES) {
      throw BackupService.tooLarge();
    }
    return ResponseEntity.status(HttpStatus.CREATED).body(service.upload(userId, body));
  }

  @GetMapping
  Map<String, List<BackupResponse>> list(@RequestAttribute(AuthInterceptor.USER_ID) long userId) {
    return Map.of("items", service.list(userId));
  }

  @GetMapping("/latest")
  ResponseEntity<byte[]> latest(@RequestAttribute(AuthInterceptor.USER_ID) long userId) {
    return file(service.latest(userId));
  }

  @GetMapping("/{id}")
  ResponseEntity<byte[]> get(
      @RequestAttribute(AuthInterceptor.USER_ID) long userId, @PathVariable String id) {
    return file(service.get(userId, id));
  }

  @DeleteMapping
  ResponseEntity<Void> deleteAll(@RequestAttribute(AuthInterceptor.USER_ID) long userId) {
    service.deleteAll(userId);
    return ResponseEntity.noContent().build();
  }

  private static ResponseEntity<byte[]> file(Backup b) {
    return ResponseEntity.ok()
        .contentType(GZIP)
        .header("X-Backup-Id", b.getId().toString())
        .header("X-Backup-Created-At", BackupResponse.isoSeconds(b.getCreatedAt()))
        .body(b.getData());
  }
}
