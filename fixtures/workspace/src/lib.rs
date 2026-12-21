//! Root crate of the workspace fixture.

/// Doubles a value through the member crate.
pub fn double(value: i32) -> i32 {
    member::add(value, value)
}

#[cfg(test)]
mod tests {
    use super::double;

    #[test]
    fn doubles() {
        assert_eq!(double(2), 4);
    }
}
