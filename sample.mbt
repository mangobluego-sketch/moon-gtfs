///|
/// Embedded fictional sample feed: "Example Metro", two lines.
/// All names, coordinates, and times are invented for demonstration
/// and tests; no real agency data is included.
///
/// Line R (route R1): Harbor -> Central -> University, weekday service
/// plus a Saturday-only late trip that runs past midnight (25:10).
/// Line B (route B1): Airport -> Central -> Stadium, frequency-based
/// every 10 minutes 06:00-09:00 on weekdays.
/// 2027-01-01 (New Year) weekday service is removed and a holiday
/// service is added via calendar_dates.txt.

///|
pub fn sample_feed_files() -> Map[String, String] {
  Map([
    (
      "agency.txt",
      "agency_id,agency_name,agency_url,agency_timezone,agency_lang\n" +
      "EXM,Example Metro,https://example.invalid,Asia/Shanghai,zh\n",
    ),
    (
      "stops.txt",
      "stop_id,stop_name,stop_lat,stop_lon\n" +
      "HBR,\"Harbor, West Pier\",26.0800,119.2900\n" +
      "CTR,Central Station,26.0900,119.3000\n" +
      "UNI,University,26.1000,119.3200\n" +
      "AIR,Airport,26.0500,119.2500\n" +
      "STD,Stadium,26.1100,119.3400\n",
    ),
    (
      "routes.txt",
      "route_id,agency_id,route_short_name,route_long_name,route_type\n" +
      "R1,EXM,R,Harbor - University,1\n" +
      "B1,EXM,B,Airport - Stadium,1\n",
    ),
    (
      "calendar.txt",
      "service_id,monday,tuesday,wednesday,thursday,friday,saturday,sunday,start_date,end_date\n" +
      "WEEKDAY,1,1,1,1,1,0,0,20260101,20271231\n" +
      "SAT,0,0,0,0,0,1,0,20260101,20271231\n",
    ),
    (
      "calendar_dates.txt",
      "service_id,date,exception_type\n" +
      "WEEKDAY,20270101,2\n" +
      "HOLIDAY,20270101,1\n",
    ),
    (
      "trips.txt",
      "route_id,service_id,trip_id,trip_headsign,direction_id\n" +
      "R1,WEEKDAY,R-0700,University,0\n" +
      "R1,WEEKDAY,R-0730,University,0\n" +
      "R1,WEEKDAY,R-0800,University,0\n" +
      "R1,SAT,R-NIGHT,University (late),0\n" +
      "R1,HOLIDAY,R-HOL,University (holiday),0\n" +
      "B1,WEEKDAY,B-FREQ,Stadium,0\n",
    ),
    (
      "stop_times.txt",
      "trip_id,arrival_time,departure_time,stop_id,stop_sequence\n" +
      "R-0700,07:00:00,07:00:00,HBR,1\n" +
      "R-0700,07:10:00,07:11:00,CTR,2\n" +
      "R-0700,07:25:00,07:25:00,UNI,3\n" +
      "R-0730,07:30:00,07:30:00,HBR,1\n" +
      "R-0730,07:40:00,07:41:00,CTR,2\n" +
      "R-0730,07:55:00,07:55:00,UNI,3\n" +
      "R-0800,08:00:00,08:00:00,HBR,1\n" +
      "R-0800,08:10:00,08:11:00,CTR,2\n" +
      "R-0800,08:25:00,08:25:00,UNI,3\n" +
      "R-NIGHT,24:50:00,24:50:00,HBR,1\n" +
      "R-NIGHT,25:10:00,25:10:00,CTR,2\n" +
      "R-NIGHT,25:30:00,25:30:00,UNI,3\n" +
      "R-HOL,09:00:00,09:00:00,HBR,1\n" +
      "R-HOL,09:10:00,09:11:00,CTR,2\n" +
      "R-HOL,09:25:00,09:25:00,UNI,3\n" +
      "B-FREQ,06:00:00,06:00:00,AIR,1\n" +
      "B-FREQ,06:20:00,06:21:00,CTR,2\n" +
      "B-FREQ,06:40:00,06:40:00,STD,3\n",
    ),
    (
      "frequencies.txt",
      "trip_id,start_time,end_time,headway_secs,exact_times\n" +
      "B-FREQ,06:00:00,09:00:00,600,0\n",
    ),
  ])
}
