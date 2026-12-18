package kr.fogexplorer.server.user;

import kr.fogexplorer.server.auth.AuthInterceptor;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.RequestAttribute;
import org.springframework.web.bind.annotation.RestController;

@RestController
public class MeController {

  private final UserService userService;

  public MeController(UserService userService) {
    this.userService = userService;
  }

  /** 회원 탈퇴. 사용자, refresh token, 백업을 한 트랜잭션으로 지운다(ACC-5). */
  @DeleteMapping("/api/me")
  ResponseEntity<Void> delete(@RequestAttribute(AuthInterceptor.USER_ID) long userId) {
    userService.deleteAccount(userId);
    return ResponseEntity.noContent().build();
  }
}
