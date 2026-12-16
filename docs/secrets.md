# 비밀값 관리

이 저장소는 public이다. 커밋한 값은 지워도 기록에 남으니, 비밀값은 처음부터 저장소 밖에 둔다. 실수로 올렸다면 바로 그 키를 폐기하고 새로 발급한 뒤 팀에 알린다.

## 어디에 두나

| 값 | 두는 곳 | 저장소에 올리는 것 |
|---|---|---|
| 네이버 지도 Client ID | `app/android/local.properties`의 `NAVER_MAP_CLIENT_ID` | `app/android/local.properties.example` |
| 서버 JWT 시크릿, DB 접속 정보 | `server/src/main/resources/application-local.yml` | `application-local.yml.example` |
| 시연 서버 비밀값 | 서버 호스팅의 환경 변수 | 없음 |
| CI에 필요한 값 | GitHub Settings › Secrets and variables › Actions | 없음 |
| 릴리스 keystore | 각자 PC (발표 범위에서는 만들지 않음) | 없음 |
| 팀 공용 디버그 keystore | `app/android/keystore/debug-team.jks` | 올린다(디버그용이라 비밀이 아님) |

## `*.example` 파일 규칙

- 실제 파일과 같은 키를 두고 값만 비우거나 예시 값을 넣는다.
- 새 비밀값을 추가하면 `.example` 파일에도 키를 추가하고, 팀 채팅으로 실제 값을 전달한다.
- 실제 파일 이름은 루트 `.gitignore`에 들어 있다. 새 파일을 만들면 `.gitignore`에도 추가한다.

```yaml
# server/src/main/resources/application-local.yml.example
app:
  jwt:
    secret: "32자 이상 임의 문자열"
    access-token-minutes: 30
spring:
  datasource:
    url: jdbc:h2:mem:fogwalk
```

## 확인

- GitHub Secret scanning과 Push protection이 켜져 있어, 알려진 형식의 키는 push할 때 막힌다. 모든 키를 잡지는 못하므로 커밋 전에 `git diff --staged`를 한 번 본다.
