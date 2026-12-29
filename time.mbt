///|
/// GTFS times and dates. Times are seconds since service-day midnight
/// and may exceed 24:00:00 for after-midnight trips.

///|
/// Parse "H:MM:SS" (hour may exceed 23, e.g. "25:10:00").
/// Also accepts "H:MM". None on junk or out-of-range minute/second.
pub fn parse_gtfs_time(s : String) -> Int32? {
  let parts = split_char(trim(s), ':')
  if parts.length() != 2 && parts.length() != 3 {
    return None
  }
  guard parse_int(parts[0]) is Some(h) else { return None }
  guard parse_int(parts[1]) is Some(m) else { return None }
  let sec = if parts.length() == 3 {
    match parse_int(parts[2]) {
      Some(v) => v
      None => return None
    }
  } else {
    0
  }
  if h < 0 || h > 48 || m < 0 || m > 59 || sec < 0 || sec > 59 {
    return None
  }
  Some(h * 3600 + m * 60 + sec)
}

///|
fn split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let cur : Array[Char] = []
  for c in s.to_array() {
    if c == sep {
      out.push(String::from_array(cur[:]))
      cur.clear()
    } else {
      cur.push(c)
    }
  }
  out.push(String::from_array(cur[:]))
  out
}

///|
fn pad2(n : Int32) -> String {
  if n < 10 {
    "0" + n.to_string()
  } else {
    n.to_string()
  }
}

///|
/// Format seconds since service-day midnight as "HH:MM:SS".
/// Hours may exceed 23. Negative values get a leading '-'.
pub fn format_gtfs_time(seconds : Int32) -> String {
  if seconds < 0 {
    return "-" + format_gtfs_time(-seconds)
  }
  let h = seconds / 3600
  let m = seconds % 3600 / 60
  let sec = seconds % 60
  pad2(h) + ":" + pad2(m) + ":" + pad2(sec)
}

///|
/// Parse a GTFS date "YYYYMMDD". None on junk or impossible dates.
pub fn parse_gtfs_date(s : String) -> Date? {
  let t = trim(s)
  let chars = t.to_array()
  if chars.length() != 8 {
    return None
  }
  for c in chars {
    if !c.is_ascii_digit() {
      return None
    }
  }
  guard parse_int(String::from_array(chars[0:4])) is Some(y) else {
    return None
  }
  guard parse_int(String::from_array(chars[4:6])) is Some(m) else {
    return None
  }
  guard parse_int(String::from_array(chars[6:8])) is Some(d) else {
    return None
  }
  let date = { year: y, month: m, day: d, }
  if is_valid_date(date) {
    Some(date)
  } else {
    None
  }
}

///|
pub fn is_leap_year(year : Int32) -> Bool {
  year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

///|
pub fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
pub fn is_valid_date(date : Date) -> Bool {
  date.month >= 1 &&
  date.month <= 12 &&
  date.day >= 1 &&
  date.day <= days_in_month(date.year, date.month)
}

///|
/// Days since 1970-01-01 (Howard Hinnant's civil algorithm).
pub fn date_to_days(date : Date) -> Int32 {
  let y = if date.month <= 2 { date.year - 1 } else { date.year }
  let era = (if y >= 0 { y } else { y - 399 }) / 400
  let yoe = y - era * 400
  let mp = if date.month > 2 { date.month - 3 } else { date.month + 9 }
  let doy = (153 * mp + 2) / 5 + date.day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era * 146097 + doe - 719468
}

///|
pub fn days_to_date(days : Int32) -> Date {
  let z = days + 719468
  let era = (if z >= 0 { z } else { z - 146096 }) / 146097
  let doe = z - era * 146097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y = yoe + era * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let d = doy - (153 * mp + 2) / 5 + 1
  let m = if mp < 10 { mp + 3 } else { mp - 9 }
  { year: if m <= 2 { y + 1 } else { y }, month: m, day: d, }
}

///|
pub fn add_days(date : Date, n : Int32) -> Date {
  days_to_date(date_to_days(date) + n)
}

///|
/// 0 = Monday .. 6 = Sunday. (1970-01-01 was a Thursday.)
pub fn weekday(date : Date) -> Int32 {
  let d = date_to_days(date) % 7
  let thu_based = if d < 0 { d + 7 } else { d } // 0 = Thursday
  (thu_based + 3) % 7
}

///|
pub fn format_date(date : Date) -> String {
  date.year.to_string() + "-" + pad2(date.month) + "-" + pad2(date.day)
}
