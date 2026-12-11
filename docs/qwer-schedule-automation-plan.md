# QWER 일정 수집·관리자 승인 기획

작성일: 2026-12-09 (KST)

운영 상태 (2026-12-11 KST): 매일 오전 10시 18분 후보 수집과 비공개 저장을 활성화했다. 운영 수동 실행에서 후보 저장과 관리자 웹 표시를 확인했다. 첫 예약 실행은 확인 전이다. 자동 발행은 꺼져 있으며, 공개 일정은 관리자 수동 승인으로만 발행한다.

## 1. 목표와 운영 흐름

QWER 일정을 직접 검색하고 Swift 모델에 옮기는 작업을 줄인다. **나무위키에서 후보를 자동 수집하고, 운영자가 관리자 웹에서 승인한 일정만 공용 캘린더에 발행한다.** 자동 발행은 이번 범위에서 제외한다.

1. GitHub Actions가 매일 오전 10시 18분(KST)에 나무위키의 `QWER/공연 및 행사` 문서를 읽는다. 실제 시작 시각은 지연될 수 있으며, 필요하면 수동으로 다시 실행한다.
2. 수집기는 일정 후보를 비공개 Firestore 컬렉션 `scheduleCandidates`에 저장한다. GitHub Actions 실행 요약에는 수집 상태와 건수를 남긴다.
3. 운영자는 관리자 웹에 로그인해 후보의 제목, 현지 날짜, 시간, 장소, 중복 가능성을 확인한다. 위버스와 공식 네이버 카페 등을 참고할 수 있으며 수동 발행 시 공식 출처 링크 입력은 선택 사항이다.
4. 운영자가 승인하면 호환되는 문서를 공용 `schedules`에 발행한다. 배포된 앱은 기존 동기화 시점에 일정을 받는다.

첫 범위는 국내외 공연·행사다. 시간 미정과 여러 날 행사에서 실제 출연일 미확정을 구분한다. 수집 링크와 선택 입력한 공식 링크는 비공개로 유지하며 새 공개 일정 문서에는 저장하지 않는다. 앱의 `QWER 일정 추가` 화면에서 저장하는 개인 일정은 기기 로컬에 저장된다.

## 2. 무료 운영과 권한

- 기존 Firestore와 GitHub Actions를 이용하고, 관리자 웹은 정적 배포를 우선 검토한다. 결제 연결이나 별도 유료 서버 없이 인증·규칙으로 구현할 수 있는지 먼저 검증한다.
- Firecrawl 기본 Markdown 수집은 페이지당 1크레딧으로 정상 예약 기준 월 28~31크레딧이 예상된다. 수동 실행은 별도이며 무료 정책을 운영 전 확인한다. `FIRECRAWL_API_KEY`는 GitHub 저장소 시크릿으로 관리한다.
- 운영 관리자 웹은 Firebase Authentication의 Google 로그인을 사용하고, 등록된 운영자 UID를 Security Rules에서 확인한다. Google 로그인 성공만으로는 후보 조회·편집이나 공용 일정 발행 권한이 생기지 않는다.
- 수집 작업에는 후보 생성·갱신 권한만 부여한다. Firestore 클라이언트 쓰기는 규칙으로 제한하고, Admin SDK나 IAM 자격 증명은 Security Rules 적용을 받지 않으므로 수집용으로 공용 일정까지 쓸 수 있는 자격 증명을 배포하지 않는다. 수집 인증은 제한된 요청 주체를 별도로 마련하고 테스트로 확인한 뒤 연결한다.
- 기존 앱의 공용 일정 조회를 유지할 수 있는지 배포된 규칙을 확인한다. 현재 운영 규칙과 요금제는 연결 전에 확인한다. Firestore 쓰기 권한 변경은 기존 관리자 작업에도 영향을 줄 수 있으므로 사용 중인 등록 경로도 확인한다.

## 3. 개발 피처와 완료 기준

| 순서 | 피처 | 범위 | 완료 기준 |
| --- | --- | --- | --- |
| 1 | 수집기와 후보 데이터 | 기존 파서를 재사용해 날짜·제목·장소·출처·수집 시각·검토 사유를 구조화한다. 동일 출처와 회차를 추적할 후보 ID를 만든다. | 같은 자료를 두 번 읽어도 후보가 늘어나지 않는다. 수집 실패, 파싱 실패, 정상 0건을 구분한다. 여러 날 행사에는 실제 출연일 확인이 표시된다. |
| 2 | 인증과 접근 권한 | 관리자 로그인, 운영자 UID 검증, 비공개 후보 컬렉션, 수집 작업의 권한을 구성한다. Firebase Emulator에서 먼저 검증한다. | 비로그인·일반 사용자는 후보에 접근하거나 공용 일정을 쓸 수 없다. 수집 계정은 공용 일정을 쓸 수 없다. 기존 앱의 조회는 유지된다. |
| 3 | 관리자 웹 검토 화면 | 검토 대기 목록, 원본·공식 출처 링크, 날짜·시간·장소·멤버·카테고리 편집, 보류 기능을 제공한다. 수집 원문에서 해석한 값과 운영자가 수정한 값을 구분한다. | 운영자가 앱에 다시 입력하지 않고 웹에서 검토한다. 후보 재수집으로 운영자의 수정이나 보류 상태가 덮어쓰이지 않는다. |
| 4 | 승인·발행 | 기존 Firestore 일정과 대조하고, 승인할 때만 공용 문서와 발행 상태·감사 기록을 함께 저장한다. 신규 발행부터 제공한다. | 같은 후보를 연속 승인하거나 저장 실패 후 다시 시도해도 한 건만 발행된다. 앱에서 날짜·시간·장소가 정상 표시되고 승인자·발행 시각·문서 ID를 확인할 수 있다. |
| 5 | 예약 실행과 운영 전환 | GitHub Actions를 후보 저장에 연결하고, 마지막 성공 시각과 건수를 표시한다. 처음에는 후보만 수집해 기존 수동 운영과 비교한다. | 약 2주간 누락·오탐·중복을 기록한다. 표본이 부족하면 관찰을 연장한다. 테스트 환경에서 권한·승인·앱 표시를 검증한 후 운영 발행을 연결한다. |

### 후보 상태와 변경 처리

- 후보 상태는 `검토 대기`, `보류`, `발행 완료`로 시작한다. 수집 실패는 후보 상태와 분리해 실행 이력에서 확인한다.
- 기존 문서 ID는 날짜·제목·장소·카테고리에 따라 바뀐다. 발행한 공용 문서의 ID를 후보에 남겨 같은 일정의 후속 변경을 추적한다. 동일 행사 여부가 불확실하면 운영자가 확인한다.
- 승인 전 공식 출처를 확인한다. 시간이 미정이면 시작 알림을 만들지 않는 앱 동작도 확인한다. 예매 시작 시각을 공연 시작 시각으로 저장하지 않는다.
- 변경과 취소는 관리자 화면에 확인 대상으로 표시한다. 첫 버전에서는 기존 일정을 덮어쓰거나 삭제하기 전에 운영자가 처리할 문서를 직접 확인한다. 출처에서 일정이 사라지거나 수집에 실패해도 취소로 간주하지 않는다.

## 4. 현재 코드와 운영 점검

- 관리자 웹은 `admin/`에 있다. Firebase Auth 데모 계정으로 로그인하며 수집 원본은 `scheduleCandidates`, 검토자 수정과 보류 상태는 `scheduleReviews`에 각각 저장한다. 로컬 주소에서만 데모 프로젝트에 접속한다.
- 저장소 루트에서 아래 명령을 실행한 뒤 `http://127.0.0.1:8767/`을 열고 데모 계정 `operator@example.test` / `local-demo-only`로 로그인한다. 데모 데이터는 에뮬레이터 종료 시 초기화된다.

```sh
npx --yes firebase-tools emulators:exec --only auth,firestore --project demo-rockcrab --config firebase-local/firebase.json "node firebase-local/seed-admin.mjs && python3 -m http.server 8767 --bind 127.0.0.1 --directory admin"
```

- GitHub Actions는 검토표와 임시 후보 JSON을 만든다. 저장 옵션을 켜면 수집 전용 Firebase Auth 계정으로 로그인해 `scheduleCandidates`를 갱신한다. 후보는 파일로 공유하지 않으며 검토 기록은 `scheduleReviews`에 따로 보관한다.
- 관리자 웹에서 참여 멤버를 선택한 뒤 `승인 및 발행`을 선택한다. 공식 출처는 입력하지 않아도 된다. 승인자, 승인 시각, 공용 문서 ID는 후보 ID로 추적할 수 있다. 발행 완료 문서는 이번 범위에서 읽기 전용이다.
- 데모 규칙은 운영자가 승인 문서와 공용 일정을 함께 생성하도록 제한한다. 운영 반영 전에 배포된 규칙과 합치고 기존 일정 조회를 다시 검증한다.
- 기존 Swift 저장 방식의 해시 ID와 정확히 일치하는 일정은 발행 단계에서 걸러낸다. UUID로 등록한 일정이나 제목·장소 표기가 다른 일정은 검토자가 직접 대조한다.
- 데모 검증 명령은 `npx --yes firebase-tools emulators:exec --only firestore --project demo-rockcrab --config firebase-local/firebase.json "node firebase-local/check-rules.mjs"`다. 최신 CLI에는 Java 21 이상이 필요하다. Java 11에서는 로컬 검증에 `firebase-tools@13.35.1`을 사용했다.
- 후보 저장에는 출처, 날짜, 제목, 장소, 서버 수집 시각과 검토 메모를 사용한다. 장소 충돌 시 수집된 장소는 검토 메모에 남는다. 재수집은 날짜와 출처를 유지하며 운영자 검토 문서를 건드리지 않는다.
- `--json-output 파일경로`를 지정하면 버전, 해석하지 못한 행 수, 후보 배열을 로컬 JSON으로 저장한다. 후보 ID는 출처·정규화된 제목·현지 날짜를 기준으로 한다. 장소 수정은 같은 ID를 유지하고, 같은 이름과 날짜에 여러 장소가 있으면 한 후보에서 모두 검토한다. 제목이나 날짜가 바뀌면 별도 후보가 될 수 있으므로 운영자가 기존 행사와 대조한다.
- 일반 행사, 월드 투어, 팬 콘서트 표의 열 순서를 구분한다. 요일이 붙은 날짜, 행에 연도가 명시된 날짜, 짧은 연말 범위를 읽는다. 날짜의 연도를 판별할 수 없거나 8일보다 긴 범위는 공연일을 추정하지 않고 미해석 행으로 남긴다.
- 현재 연도 이후 또는 연도 불명인 날짜 미해석 행은 날짜를 비워 후보에 저장한다. 관리자는 원본 날짜 표기와 링크를 보고 날짜를 보완할 수 있다. 명백한 과거 연도 미해석 행은 집계에만 남는다.
- 자동 발행 미리보기는 읽기 전용이다. 운영자가 공식 공지를 대조해 확인 표시를 저장하고, 필수 정보가 갖춰졌으며, 공개 일정 조회가 성공하고 중복 의심이 없을 때만 표시한다. 수정하면 확인 표시를 다시 받아야 한다. 운영 규칙을 함께 배포하기 전에는 새 필드를 저장하지 않는다.
- 로컬에서 `python3 -B scripts/qwer_schedule_review.py --markdown 파일경로`로 저장한 Markdown을 검증할 수 있다. 라이브 수집은 `FIRECRAWL_API_KEY`를 설정한 뒤 같은 명령에서 `--markdown` 옵션을 뺀다.
- 운영에서 우선 볼 항목은 누락을 일으키는 표 형식, 중복 검토에 드는 시간, Firestore 읽기 사용량이다. 앱은 공용 일정 컬렉션 전체를 조회하므로 무료 한도 여유를 확인한다.
- 공개 GitHub 저장소의 예약 실행은 지연될 수 있으며 60일 동안 활동이 없으면 비활성화될 수 있다. 마지막 성공 실행을 확인하고 필요하면 수동으로 실행한다.

## 5. 운영 상태와 점검

- GitHub Actions의 `QWER_COLLECTION_ENABLED`와 `QWER_CANDIDATE_STORAGE_ENABLED`를 모두 `true`로 운영한다. 비공개 저장만 중단하려면 두 번째 설정을 끄고, 수집 요청까지 중단하려면 첫 번째 설정을 끈다.
- Firecrawl 무료 플랜과 Firebase Spark를 유지한다. 정상 예약은 하루 한 페이지 수집이며, 무료 한도가 부족해도 유료 플랜으로 전환하지 않는다.
- 첫 예약 실행은 Actions의 `schedule` 실행 기록과 비공개 후보 저장 건수로 확인한다. 약 2주간 기존 수동 일정과 비교해 누락·오탐·중복을 기록하고, 수동 발행한 일정의 앱 표시를 확인한다.
- 자동 발행은 미리보기만 제공한다. 현재 공식 확인은 관리자 체크에 의존한다. 공식 공지에서 실제 출연일·시각·장소를 자동으로 대조하고, 중복 또는 취소·변경 의심 시 발행하지 않는 흐름을 검증하기 전에는 운영 쓰기를 추가하지 않는다.

### 설정 재구성 절차

1. 운영 `(default)`에는 공개 일정 읽기만 허용하고 클라이언트 쓰기를 막는 기준 규칙(`firebase-local/schedules-read-only.rules`)을 게시했다. 자동화용 규칙(`firebase-local/firestore.rules`)은 이 공개 읽기를 유지하며, 등록된 관리자에게 승인과 같은 작업으로 신규 일정을 생성할 수 있는 권한만 추가한다. 배포 직전 운영 활성 규칙과 `scheduleRoles`의 기존 데이터를 확인한다. 문제가 생기면 기준 규칙으로 되돌리고 GitHub의 후보 저장 및 관리자 웹을 끈다.
2. Firebase Authentication에 수집 전용 이메일 계정을 만들고 해당 UID의 `scheduleRoles/{uid}`에 `role: collector`를 관리 권한으로 등록한다. 운영자와 다른 계정으로 유지한다.
3. GitHub 저장소 변수 `QWER_FIREBASE_PROJECT_ID`와 시크릿 `FIRECRAWL_API_KEY`, `QWER_FIREBASE_WEB_API_KEY`, `QWER_COLLECTOR_EMAIL`, `QWER_COLLECTOR_PASSWORD`를 설정한다.
4. 워크플로를 기본 브랜치에 반영한 뒤 `QWER_COLLECTION_ENABLED=true`로 설정하고 수동 실행으로 요약을 확인한다. 이때 `QWER_CANDIDATE_STORAGE_ENABLED`는 비워 두어 Firestore 쓰기 없이 검증한다. 후보 쓰기 권한을 확인한 뒤에만 해당 변수를 `true`로 바꾼다. 저장이 일부 완료된 뒤 실패하면 실행 요약에서 건수를 확인하고 재실행한다. 같은 문서 ID로 다시 저장된다.
5. 후보를 약 2주간 기존 수동 일정과 비교한다. Firebase Authentication에서 Google 제공업체를 켜고 실제 GitHub Pages 호스트를 승인된 도메인에 추가한다(호스트명만, 경로 제외). GitHub 저장소 변수 `QWER_ADMIN_FIREBASE_CONFIG`에 운영 Firebase 웹 앱의 `projectId`, `apiKey`, `appId`, `authDomain`을 포함하는 JSON을 설정한다. `authDomain`은 `rockcrabcalendar-9e261.firebaseapp.com`이다. Firebase 웹 설정은 브라우저에 공개되므로 비밀번호나 서비스 계정 키를 넣지 않는다.
6. `QWER_ADMIN_ENABLED=true`로 설정하고 `pages` 워크플로를 수동 실행한다. 기존 GitHub Pages 주소의 `/admin/`에서 운영자가 Google로 처음 로그인하면, 권한을 부여하기 전에는 후보 화면이 열리지 않아야 한다. Firebase Authentication에서 본인 계정의 UID를 확인하고 `scheduleRoles/{uid}`에 `role: operator`를 등록한 뒤 다시 로그인한다. 역할 없는 Google 계정은 계속 접근이 거부되는지 확인한 뒤 실제 일정에 대해 승인하고 앱에서 표시를 확인한다. 관리자 웹 배포를 되돌리려면 해당 변수를 끄고 Pages를 다시 실행한다. 접근 권한은 Pages 노출 여부와 별개이므로 필요하면 Firebase에서도 관리자 역할을 해제한다.

`scheduleRoles`는 앱이나 웹에서 읽거나 수정할 수 없다. 프로젝트 권한이 있는 운영자가 Firebase Authentication의 UID를 확인한 뒤 콘솔에서 역할을 등록한다. Firebase 콘솔에 로그인한 Google 계정과 관리자 웹의 Firebase Authentication 계정은 별개다. 계정 암호는 문서, 코드, 채팅에 남기지 않는다.

수집 전용 로그인과 재실행을 포함한 로컬 검증 명령

```sh
npx --yes firebase-tools emulators:exec --only auth,firestore --project demo-rockcrab --config firebase-local/firebase.json "node firebase-local/check-rules.mjs --collector"
```

## 참고

- [나무위키 QWER 공연 및 행사](https://namu.wiki/w/QWER/공연%20및%20행사), [문서 라이선스](https://creativecommons.org/licenses/by-nc-sa/2.0/kr/)
- [QWER 공식 Weverse 공지](https://weverse.io/qwer/notice), [네이버 공식 카페 일정](https://cafe.naver.com/f-e/cafes/30157532/menus/130)
- [Firecrawl 무료 플랜](https://www.firecrawl.dev/pricing), [GitHub Actions 요금](https://docs.github.com/en/actions/concepts/billing-and-usage), [예약 실행 조건](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule)
- [Firestore 무료 한도](https://firebase.google.com/docs/firestore/pricing)
