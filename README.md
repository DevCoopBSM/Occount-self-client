# Occount Self Client

셀프 카운터 애플리케이션을 위한 Flutter 프로젝트입니다.

## 개요

`occount_self`는 사용자가 셀프 서비스 방식으로 상품을 스캔하고 결제할 수 있도록 설계된 Flutter 애플리케이션입니다. 바코드 스캔, 상품 관리, 결제 처리, 사용자 인증 기능을 포함하고 있습니다.

## 주요 기능

- **바코드 스캔**: 바코드를 스캔하여 장바구니에 상품을 추가합니다.
- **상품 관리**: 장바구니 상품 관리, 바코드 없는 상품 직접 선택 지원.
- **전체 상품 검색**: 결제 화면에서 `전체 상품`을 열고 상품명 일부를 입력하면 선택한 카테고리의 목록에서 검색합니다. 검색어를 지우면 해당 카테고리의 목록으로 돌아갑니다.
- **결제 처리**: 포인트 단독(`PAYMENT`) 및 포인트+카드 혼합(`MIXED`) 결제 지원.
- **사용자 인증**: 바코드 + PIN 기반 KIOSK_TOKEN 인증.

## 시작하기

### 환경 변수 설정

API 서버 주소는 `--dart-define`으로 주입합니다. **하드코딩 금지.**

```bash
# 개발 실행
flutter run --dart-define=API_HOST=http://YOUR_SERVER_IP/api/v3

# 릴리즈 빌드
flutter build apk --dart-define=API_HOST=http://YOUR_SERVER_IP/api/v3
```

| 변수 | 설명 | 필수 |
|------|------|------|
| `API_HOST` | API 서버 Base URL (예: `http://192.168.1.100/api/v3`) | 

### 의존성 설치 및 실행

```bash
git clone <repository-url>
cd occount_self
flutter pub get
flutter run --dart-define=API_HOST=http://YOUR_SERVER_IP/api/v3
```

## API 연동

**Base URL**: `--dart-define=API_HOST` 로 주입
**인증 방식**: 로그인 시 발급된 `KIOSK_TOKEN` → `Authorization: Bearer <token>` 헤더

회원 주문의 상태 조회·SSE·취소에는 회원 JWT를 전달합니다. 비회원 주문은 생성 응답의 `guest_order_token`을 해당 결제 흐름의 메모리에만 보관하고, 후속 요청의 `X-Order-Token`으로 전달합니다. 구버전 백엔드가 토큰을 반환하지 않으면 이 헤더를 생략합니다. 주문 생성·취소에는 `X-Kiosk-Id`를 계속 전달합니다.

### 주요 흐름

```
1. POST /auth/kiosk/login         → 응답 헤더 Authorization에서 토큰 추출
2. GET  /users/pre-order-info     → 사용자 이름 조회
3. GET  /wallet/point             → 보유 포인트 조회
4. GET  /items/{barcode}          → 바코드 상품 조회 (path param)
5. POST /orders                   → 주문 생성 및 비동기 결제 시작
6. GET  /orders/{orderId}/stream  → SSE로 결제 결과 확인 (실패 시 상태 조회 폴링)
```

SSE와 폴링이 모두 실패하거나 취소 응답만으로 결과를 알 수 없으면 새 주문을 만들지 않습니다. **주문 상태 다시 확인**으로 같은 주문을 폴링합니다. 앱을 종료하면 메모리의 비회원 토큰은 복구할 수 없으므로, 재결제 전에 운영자가 주문 ID로 백엔드의 최종 상태를 확인해야 합니다.

### 결제 타입 결정

| 조건 | 타입 |
|------|------|
| 포인트 ≥ 총액 | `PAYMENT` (포인트 단독) |
| 포인트 < 총액 | `MIXED` (포인트 + 카드) |

## 프로젝트 구조

```
lib/
├── api/            # HTTP 클라이언트, 설정, 엔드포인트
├── Dto/            # Data Transfer Objects
├── exception/      # 커스텀 예외 클래스
├── models/         # 도메인 모델 (fromJson/toJson)
├── provider/       # 상태 관리 (Provider 패턴)
├── services/       # 비즈니스 로직 & API 호출
├── ui/             # UI 컴포넌트
└── utils/          # 유틸리티 (API 키 생성 등)
```
