//! Module with an unsafe block, for Miri.

/// Returns the first byte.
pub fn first(bytes: &[u8]) -> Option<u8> {
    if bytes.is_empty() {
        return None;
    }
    // SAFETY: the slice has at least one byte.
    Some(unsafe { *bytes.as_ptr() })
}

#[cfg(test)]
mod tests {
    use super::first;

    #[test]
    fn reads_the_first_byte() {
        assert_eq!(first(&[7, 8]), Some(7));
        assert_eq!(first(&[]), None);
    }
}
