package kr.fogexplorer.server.user;

import kr.fogexplorer.server.auth.RefreshTokenRepository;
import kr.fogexplorer.server.backup.BackupRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class UserService {

  private final UserRepository users;
  private final RefreshTokenRepository refreshTokens;
  private final BackupRepository backups;

  public UserService(
      UserRepository users, RefreshTokenRepository refreshTokens, BackupRepository backups) {
    this.users = users;
    this.refreshTokens = refreshTokens;
    this.backups = backups;
  }

  @Transactional
  public void deleteAccount(long userId) {
    backups.deleteByUserId(userId);
    refreshTokens.deleteByUserId(userId);
    users.deleteById(userId);
  }
}
