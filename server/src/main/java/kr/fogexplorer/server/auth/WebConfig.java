package kr.fogexplorer.server.auth;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.servlet.config.annotation.InterceptorRegistry;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/** 명세서 7-1에서 인증이 필요한 경로. */
@Configuration
class WebConfig implements WebMvcConfigurer {

  private final AuthInterceptor authInterceptor;

  WebConfig(AuthInterceptor authInterceptor) {
    this.authInterceptor = authInterceptor;
  }

  @Override
  public void addInterceptors(InterceptorRegistry registry) {
    registry.addInterceptor(authInterceptor).addPathPatterns("/api/me", "/api/backups/**");
  }
}
