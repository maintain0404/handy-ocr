use std::{
    env,
    path::PathBuf,
    process::{Command, exit},
};

fn main() {
    println!("cargo:rerun-if-changed=native/HandyOCRBridge.swift");

    if env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("macos") {
        eprintln!("Handy OCR can only be built for macOS.");
        exit(1);
    }

    let out_dir = PathBuf::from(env::var_os("OUT_DIR").expect("OUT_DIR is set by Cargo"));
    let helper = out_dir.join("handy-ocr-helper");
    let module_cache = out_dir.join("swift-module-cache");
    std::fs::create_dir_all(&module_cache).expect("failed to create Swift module cache");
    let target_arch = match env::var("CARGO_CFG_TARGET_ARCH").as_deref() {
        Ok("aarch64") => "arm64",
        Ok("x86_64") => "x86_64",
        Ok(other) => {
            eprintln!("Unsupported macOS architecture: {other}");
            exit(1);
        }
        Err(error) => {
            eprintln!("Could not determine the target architecture: {error}");
            exit(1);
        }
    };
    let deployment_target = format!("{target_arch}-apple-macos13.0");

    let status = Command::new("xcrun")
        .env("CLANG_MODULE_CACHE_PATH", &module_cache)
        .env("SWIFT_MODULECACHE_PATH", &module_cache)
        .args([
            "swiftc",
            "-O",
            "-target",
            &deployment_target,
            "-framework",
            "AppKit",
            "-framework",
            "Vision",
            "native/HandyOCRBridge.swift",
            "-o",
        ])
        .arg(&helper)
        .status()
        .expect("failed to launch xcrun swiftc");

    if !status.success() {
        eprintln!("Failed to compile the native macOS bridge.");
        exit(1);
    }

    println!(
        "cargo:rustc-env=HANDY_OCR_BUILD_HELPER={}",
        helper.display()
    );
}
