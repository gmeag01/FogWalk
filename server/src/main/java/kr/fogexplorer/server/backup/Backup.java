package kr.fogexplorer.server.backup;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.FetchType;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.JoinColumn;
import jakarta.persistence.ManyToOne;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;
import kr.fogexplorer.server.user.User;

/** 명세서 6-1 {@code backups}. data는 업로드를 직전 백업과 합친 gzip 파일이다(7-4). */
@Entity
@Table(name = "backups")
public class Backup {

  // id를 직접 넣으면 save()가 merge로 가서 SELECT 한 번과 data 복사가 더 생긴다
  @Id
  @GeneratedValue(strategy = GenerationType.UUID)
  private UUID id;

  @ManyToOne(fetch = FetchType.LAZY, optional = false)
  @JoinColumn(name = "user_id", nullable = false)
  private User user;

  @Column(name = "format_version", nullable = false)
  private int formatVersion;

  @Column(length = 10, nullable = false)
  private String platform;

  @Column(name = "app_version", length = 20, nullable = false)
  private String appVersion;

  @Column(name = "size_bytes", nullable = false)
  private int sizeBytes;

  @Column(name = "visited_cells", nullable = false)
  private int visitedCells;

  @Column(name = "passed_cells", nullable = false)
  private int passedCells;

  @Column(nullable = false)
  private int pins;

  @Column(nullable = false)
  private int sessions;

  @Column(nullable = false, length = BackupService.MAX_UPLOAD_BYTES)
  private byte[] data;

  @Column(name = "created_at", nullable = false)
  private Instant createdAt;

  protected Backup() {}

  Backup(User user, BackupFile.Summary s, byte[] data, Instant createdAt) {
    this.user = user;
    this.formatVersion = s.formatVersion();
    this.platform = s.platform();
    this.appVersion = s.appVersion();
    this.sizeBytes = data.length;
    this.visitedCells = s.visitedCells();
    this.passedCells = s.passedCells();
    this.pins = s.pins();
    this.sessions = s.sessions();
    this.data = data;
    this.createdAt = createdAt;
  }

  UUID getId() {
    return id;
  }

  byte[] getData() {
    return data;
  }

  Instant getCreatedAt() {
    return createdAt;
  }

  BackupResponse toResponse() {
    return BackupResponse.of(
        id, createdAt, sizeBytes, formatVersion, platform, visitedCells, passedCells, pins, sessions);
  }
}
