package kr.fogexplorer.server.user;

import kr.fogexplorer.server.auth.RefreshTokenRepository;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class UserService {

  private final UserRepository users;
  private final RefreshTokenRepository refreshTokens;

  public UserService(UserRepository users, RefreshTokenRepository refreshTokens) {
    this.users = users;
    this.refreshTokens = refreshTokens;
  }

  @Transactional
  public void deleteAccount(long userId) {
    refreshTokens.deleteByUserId(userId);
    users.deleteById(userId);
  }
}
