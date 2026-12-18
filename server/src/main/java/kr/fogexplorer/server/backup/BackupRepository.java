package kr.fogexplorer.server.backup;

import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface BackupRepository extends JpaRepository<Backup, UUID> {

  /** 목록은 파일 본문(data)을 읽지 않는다. */
  @Query(
      "select new kr.fogexplorer.server.backup.BackupRepository$Row(b.id, b.createdAt, b.sizeBytes,"
          + " b.formatVersion, b.platform, b.visitedCells, b.passedCells, b.pins, b.sessions)"
          + " from Backup b where b.user.id = :userId order by b.createdAt desc")
  List<Row> listNewestFirst(long userId);

  Optional<Backup> findFirstByUser_IdOrderByCreatedAtDesc(long userId);

  Optional<Backup> findByIdAndUser_Id(UUID id, long userId);

  @Modifying
  @Query("delete from Backup b where b.user.id = :userId")
  int deleteByUserId(long userId);

  record Row(
      UUID id,
      java.time.Instant createdAt,
      int sizeBytes,
      int formatVersion,
      String platform,
      int visitedCells,
      int passedCells,
      int pins,
      int sessions) {

    BackupResponse toResponse() {
      return BackupResponse.of(
          id, createdAt, sizeBytes, formatVersion, platform, visitedCells, passedCells, pins,
          sessions);
    }
  }
}
