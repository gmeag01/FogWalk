# 브랜치·커밋·PR 규칙

GitHub Flow를 쓴다. `main` 하나를 두고, 기능마다 짧은 브랜치를 따서 PR로 합친다. 기간이 4주로 짧고 버전 릴리스 없이 시연 하나를 목표로 하므로 `develop`·`release` 브랜치는 두지 않는다.

## 브랜치

```bash
git switch main
git pull
git switch -c feat/d-backup-api
```

- 이름: `<종류>/<파트>-<설명>`. 설명은 영어 소문자와 하이픈
- 종류: `feat`, `fix`, `refactor`, `test`, `docs`, `chore`
- 파트: `a`~`e`, 여럿이 함께 하는 일은 `team`
- 2~3일 안에 PR로 합친다. 작업이 길면 "API 뼈대 → 저장 → 오류 처리"처럼 잘라서 먼저 합친다.
- 하루 한 번은 `main`을 받아 온다. 공유 브랜치가 아니면 rebase, 다른 사람과 같이 쓰는 브랜치면 merge를 쓴다.

```bash
git fetch origin
git rebase origin/main        # 혼자 쓰는 브랜치
git push --force-with-lease   # rebase 뒤 자기 브랜치에만
```

`--force-with-lease`는 자기 브랜치에만 쓴다. `main`에는 force push가 막혀 있다.

## 커밋

형식은 `<종류>(<파트>): <요약>`이다.

```
feat(d): 백업 업로드 API 추가
fix(a): 확대 단계 바뀔 때 안개 깜빡임 수정
test(b): 골든 테스트에 차량 구간 기록 추가
chore(team): flutter_naver_map 1.4.4로 고정
```

- 요약은 한국어 한 줄(50자 안팎), 마침표 없음
- 왜 바꿨는지 설명이 필요하면 빈 줄 다음 본문에 적는다.
- 한 커밋에 한 가지 변경만 담는다. 포맷 정리만 하는 커밋은 따로 만든다.
- Squash merge를 쓰므로 PR 안의 중간 커밋은 자유롭게 써도 된다. `main`에 남는 것은 PR 제목이다.

## PR

1. 브랜치를 push하고 PR을 연다. 제목은 커밋 형식을 따른다.
2. 템플릿을 채운다: 무엇을 바꿨는지, 어떻게 확인했는지, 관련 노션 작업
3. 리뷰어는 CODEOWNERS로 자동 지정된다. 남의 폴더를 고쳤거나 공통 계약을 바꿨으면 그 담당자를 직접 추가한다.
4. 승인 1명, CI 통과, 리뷰 대화 해결이 끝나면 PR 작성자가 Squash merge한다.
5. 노션 작업 상태를 바꾼다([notion-tasks.md](notion-tasks.md)).

리뷰는 요청받은 날 안에 보는 것을 목표로 한다. 하루 넘게 리뷰가 없으면 팀 채팅에서 다시 요청한다.

AI 에이전트는 PR을 열고 리뷰를 반영하기까지만 한다. 머지와 저장소 설정 변경은 사람이 한다.

## 저장소 설정

`main`에는 다음 규칙(Ruleset `main-protection`)이 걸려 있다.

| 규칙 | 값 |
|---|---|
| PR 필수 | 승인 1명. 새 커밋이 올라오면 기존 승인 취소 |
| 대화 해결 | 필수 |
| 머지 방식 | Squash만 |
| 선형 기록 | 필수 |
| 삭제, force push | 금지 |
| CI 통과 | CI가 한 번 돈 뒤 `CI result` 검사를 필수로 지정 |

## 시연 버전 표시

1. 15. 최종본에는 태그를 붙인다. 발표 직전에 문제가 생기면 이 태그로 돌아간다.

```bash
git tag -a demo-v1 -m "1. 18. 발표 시연본"
git push origin demo-v1
```
