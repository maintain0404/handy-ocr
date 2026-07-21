# Handy OCR

[English](README.md)

Handy OCR은 전역 단축키로 macOS 영역 캡처를 시작하고, Apple Vision으로
한국어와 영어 텍스트를 인식해 클립보드에 복사하는 메뉴바 앱입니다.

## 주요 기능

- 기본 전역 단축키: `⌘⇧2`
- macOS 기본 영역 선택 캡처 UI
- Apple Vision 기반 온디바이스 한국어·영어 OCR
- OCR 성공 및 실패 모달
- 메뉴바의 `Settings…`에서 단축키 변경
- 변경한 단축키를 `~/Library/Application Support/HandyOCR/shortcut.txt`에 저장

## 요구 사항

- macOS 13 이상
- Apple Silicon 또는 Intel Mac
- Rust toolchain
- Xcode Command Line Tools 또는 Xcode

## 빌드

개발 빌드:

```sh
cargo build
```

실행 가능한 앱 번들 생성:

```sh
chmod +x scripts/build-app.sh
./scripts/build-app.sh
```

완성된 앱은 `dist/Handy OCR.app`에 생성됩니다.

## 사용 방법

1. `Handy OCR.app`을 실행합니다.
2. 최초 실행 시 macOS가 요청하는 화면 기록 권한을 허용합니다.
3. `⌘⇧2`를 누르고 OCR할 화면 영역을 드래그합니다.
4. OCR이 성공하면 텍스트가 클립보드에 복사되고 결과 모달이 표시됩니다.
5. 단축키를 바꾸려면 메뉴바의 Handy OCR 아이콘에서 `Settings…`을 선택합니다.

화면 기록 권한을 다시 설정하려면 **시스템 설정 → 개인정보 보호 및 보안 →
화면 및 시스템 오디오 녹음**에서 Handy OCR을 허용하세요.

## 테스트

```sh
cargo test
```
