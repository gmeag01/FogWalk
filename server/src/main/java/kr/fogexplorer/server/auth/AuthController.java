package kr.fogexplorer.server.auth;

import jakarta.validation.Valid;
import kr.fogexplorer.server.auth.AuthDtos.LoginRequest;
import kr.fogexplorer.server.auth.AuthDtos.LoginResponse;
import kr.fogexplorer.server.auth.AuthDtos.RefreshRequest;
import kr.fogexplorer.server.auth.AuthDtos.SignupRequest;
import kr.fogexplorer.server.auth.AuthDtos.SignupResponse;
import kr.fogexplorer.server.auth.AuthDtos.TokenResponse;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/auth")
class AuthController {

  private final AuthService auth;

  AuthController(AuthService auth) {
    this.auth = auth;
  }

  @PostMapping("/signup")
  ResponseEntity<SignupResponse> signup(@Valid @RequestBody SignupRequest req) {
    return ResponseEntity.status(HttpStatus.CREATED).body(auth.signup(req.loginId(), req.password()));
  }

  @PostMapping("/login")
  LoginResponse login(@RequestBody LoginRequest req) {
    return auth.login(req.loginId(), req.password());
  }

  @PostMapping("/refresh")
  TokenResponse refresh(@RequestBody RefreshRequest req) {
    return auth.refresh(req.refreshToken());
  }

  /** 토큰이 없거나 이미 끝났어도 204. 앱은 응답과 관계없이 기기의 토큰을 지운다. */
  @PostMapping("/logout")
  ResponseEntity<Void> logout(@RequestBody RefreshRequest req) {
    auth.logout(req.refreshToken());
    return ResponseEntity.noContent().build();
  }
}
