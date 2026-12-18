package kr.fogexplorer.server.auth;

import java.time.Instant;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface RefreshTokenRepository extends JpaRepository<RefreshToken, Long> {

  Optional<RefreshToken> findByTokenHash(String tokenHash);

  @Modifying
  @Query(
      "update RefreshToken t set t.revokedAt = :now"
          + " where t.user.id = :userId and t.revokedAt is null")
  int revokeAllByUserId(long userId, Instant now);

  @Modifying
  @Query("delete from RefreshToken t where t.user.id = :userId")
  int deleteByUserId(long userId);
}
