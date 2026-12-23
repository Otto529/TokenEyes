use std::ffi::{c_char, CStr};

// Release tags v1.0 and v1.0.0 describe the same build.
fn parts(tag: &str) -> Option<[u32; 3]> {
    let tag = tag.strip_prefix(['v', 'V']).unwrap_or(tag);
    let mut parts = [0; 3];
    for (index, field) in tag.split('.').enumerate() {
        if !field.bytes().all(|b| b.is_ascii_digit()) {
            return None;
        }
        *parts.get_mut(index)? = field.parse().ok()?;
    }
    Some(parts)
}

/// # Safety
/// Both non-null arguments must point to live NUL-terminated strings.
#[no_mangle]
pub unsafe extern "C" fn tokeneyes_update_available(
    current: *const c_char,
    latest: *const c_char,
) -> i32 {
    let parse = |ptr: *const c_char| {
        if ptr.is_null() {
            return None;
        }
        parts(unsafe { CStr::from_ptr(ptr) }.to_str().ok()?)
    };
    match (parse(current), parse(latest)) {
        (Some(local), Some(remote)) => i32::from(remote > local),
        _ => -1,
    }
}

#[test]
fn release_tags() {
    assert_eq!(parts("1.0.0"), parts("v1.0"));
    assert!(parts("v1.10.0").unwrap() > parts("1.9.9").unwrap());
    for bad in ["", "v1.2-beta", "v1..2", "1.2.3.4", "latest"] {
        assert_eq!(parts(bad), None);
    }
}
