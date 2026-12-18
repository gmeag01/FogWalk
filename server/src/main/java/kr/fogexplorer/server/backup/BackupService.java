package kr.fogexplorer.server.backup;

import java.time.Clock;
import java.util.List;
import java.util.UUID;
import kr.fogexplorer.server.common.ApiException;
import kr.fogexplorer.server.user.UserRepository;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import tools.jackson.databind.ObjectMapper;

/** 백업 업로드·목록·내려받기·삭제. 명세서 7-4. */
@Service
public class BackupService {

  static final int MAX_UPLOAD_BYTES = 10 * 1024 * 1024;
  static final int KEEP_PER_USER = 5;

  private final BackupRepository backups;
  private final UserRepository users;
  private final ObjectMapper json;
  private final Clock clock;

  BackupService(BackupRepository backups, UserRepository users, ObjectMapper json, Clock clock) {
    this.backups = backups;
    this.users = users;
    this.json = json;
    this.clock = clock;
  }

  static ApiException tooLarge() {
    return new ApiException(
        HttpStatus.CONTENT_TOO_LARGE, "BACKUP_TOO_LARGE", "백업 파일이 10MB를 넘습니다.");
  }

  @Transactional
  public BackupResponse upload(long userId, byte[] gzip) {
    BackupFile.Summary summary = BackupFile.inspect(gzip, json);
    Backup saved =
        backups.save(new Backup(users.getReferenceById(userId), summary, gzip, clock.instant()));
    // 사용자당 최근 5개만 남긴다(BAK-6)
    List<UUID> old =
        backups.listNewestFirst(userId).stream()
            .skip(KEEP_PER_USER)
            .map(BackupRepository.Row::id)
            .toList();
    backups.deleteAllByIdInBatch(old);
    return saved.toResponse();
  }

  @Transactional(readOnly = true)
  public List<BackupResponse> list(long userId) {
    return backups.listNewestFirst(userId).stream().map(BackupRepository.Row::toResponse).toList();
  }

  @Transactional(readOnly = true)
  public Backup latest(long userId) {
    return backups.findFirstByUser_IdOrderByCreatedAtDesc(userId).orElseThrow(BackupService::notFound);
  }

  @Transactional(readOnly = true)
  public Backup get(long userId, String id) {
    UUID uuid;
    try {
      uuid = UUID.fromString(id);
    } catch (IllegalArgumentException e) {
      throw notFound();
    }
    return backups.findByIdAndUser_Id(uuid, userId).orElseThrow(BackupService::notFound);
  }

  @Transactional
  public void deleteAll(long userId) {
    backups.deleteByUserId(userId);
  }

  private static ApiException notFound() {
    return new ApiException(HttpStatus.NOT_FOUND, "BACKUP_NOT_FOUND", "백업이 없습니다.");
  }
}
