///|
/// Minimal RFC 4180 CSV reader: quoted fields, "" escapes, embedded
/// commas/newlines, CRLF or LF, optional UTF-8 BOM. Zero dependencies.

///|
#derive(Eq, Debug)
pub(all) struct CsvRow {
  fields : Array[String]
  /// 1-based line where the record starts.
  line : Int
}

///|
fn is_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\r'
}

///|
pub fn trim(s : String) -> String {
  let chars = s.to_array()
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && is_space(chars[lo]) {
    lo = lo + 1
  }
  while hi > lo && is_space(chars[hi - 1]) {
    hi = hi - 1
  }
  String::from_array(chars[lo:hi])
}

///|
/// Parse CSV text into rows. Blank lines are skipped. An unterminated
/// quote yields the partial record rather than failing the whole file;
/// field-count problems are reported later as diagnostics.
pub fn parse_csv(text : String) -> Array[CsvRow] {
  let chars = text.to_array()
  let n = chars.length()
  let rows : Array[CsvRow] = []
  let mut i = 0
  // Skip BOM.
  if n > 0 && chars[0] == '\u{FEFF}' {
    i = 1
  }
  let mut line = 1
  while i < n {
    // Skip blank lines.
    if chars[i] == '\n' {
      i = i + 1
      line = line + 1
      continue
    }
    if chars[i] == '\r' {
      i = i + 1
      continue
    }
    let start_line = line
    let fields : Array[String] = []
    let mut done = false
    while !done {
      let field : Array[Char] = []
      if i < n && chars[i] == '"' {
        i = i + 1
        let mut closed = false
        while i < n && !closed {
          if chars[i] == '"' {
            if i + 1 < n && chars[i + 1] == '"' {
              field.push('"')
              i = i + 2
            } else {
              closed = true
              i = i + 1
            }
          } else {
            if chars[i] == '\n' {
              line = line + 1
            }
            field.push(chars[i])
            i = i + 1
          }
        }
        // Tolerate stray characters after the closing quote.
        while i < n && chars[i] != ',' && chars[i] != '\n' && chars[i] != '\r' {
          field.push(chars[i])
          i = i + 1
        }
      } else {
        while i < n && chars[i] != ',' && chars[i] != '\n' && chars[i] != '\r' {
          field.push(chars[i])
          i = i + 1
        }
      }
      fields.push(trim(String::from_array(field[:])))
      if i < n && chars[i] == ',' {
        i = i + 1
        // Trailing comma at end of line/record means an empty last field,
        // handled by the next iteration reading an empty field.
        if i >= n {
          fields.push("")
          done = true
        }
      } else {
        if i < n && chars[i] == '\r' {
          i = i + 1
        }
        if i < n && chars[i] == '\n' {
          i = i + 1
          line = line + 1
        }
        done = true
      }
    }
    // A record of one empty field is a blank line in disguise.
    if !(fields.length() == 1 && fields[0] == "") {
      rows.push({ fields, line: start_line })
    }
  }
  rows
}

///|
/// Parse a base-10 integer, optionally signed. None on any junk.
pub fn parse_int(s : String) -> Int? {
  let t = trim(s)
  let chars = t.to_array()
  if chars.length() == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if chars[0] == '-' || chars[0] == '+' {
    neg = chars[0] == '-'
    i = 1
  }
  if i >= chars.length() {
    return None
  }
  let mut value = 0
  while i < chars.length() {
    let c = chars[i]
    if !c.is_ascii_digit() {
      return None
    }
    value = value * 10 + (c.to_int() - '0'.to_int())
    i = i + 1
  }
  Some(if neg { -value } else { value })
}

///|
/// Parse a decimal number (no exponent needed for GTFS coordinates,
/// but a simple exponent is accepted). None on any junk.
pub fn parse_double(s : String) -> Double? {
  let t = trim(s)
  let chars = t.to_array()
  let n = chars.length()
  if n == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if chars[0] == '-' || chars[0] == '+' {
    neg = chars[0] == '-'
    i = 1
  }
  let mut value = 0.0
  let mut digits = 0
  while i < n && chars[i].is_ascii_digit() {
    value = value * 10.0 + (chars[i].to_int() - '0'.to_int()).to_double()
    digits = digits + 1
    i = i + 1
  }
  if i < n && chars[i] == '.' {
    i = i + 1
    let mut scale = 0.1
    while i < n && chars[i].is_ascii_digit() {
      value = value +
        (chars[i].to_int() - '0'.to_int()).to_double() * scale
      scale = scale / 10.0
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 {
    return None
  }
  if i < n && (chars[i] == 'e' || chars[i] == 'E') {
    i = i + 1
    let mut eneg = false
    if i < n && (chars[i] == '-' || chars[i] == '+') {
      eneg = chars[i] == '-'
      i = i + 1
    }
    let mut exp = 0
    let mut edigits = 0
    while i < n && chars[i].is_ascii_digit() {
      exp = exp * 10 + (chars[i].to_int() - '0'.to_int())
      edigits = edigits + 1
      i = i + 1
    }
    if edigits == 0 {
      return None
    }
    let mut k = 0
    while k < exp {
      value = if eneg { value / 10.0 } else { value * 10.0 }
      k = k + 1
    }
  }
  if i != n {
    return None
  }
  Some(if neg { -value } else { value })
}
