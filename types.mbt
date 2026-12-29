///|
/// A calendar date. `weekday` is derived, never stored, so it cannot drift.
#derive(Eq, Debug)
pub(all) struct Date {
  year : Int
  month : Int // 1..12
  day : Int // 1..31
}

///|
/// One validation or parse finding. `line` is 1-based; 0 means "whole file".
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  file : String
  line : Int
  code : String
  message : String
}

///|
#derive(Eq, Debug)
pub(all) struct Agency {
  agency_id : String
  agency_name : String
  agency_url : String
  agency_timezone : String
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct Stop {
  stop_id : String
  stop_name : String
  stop_lat : Double
  stop_lon : Double
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct Route {
  route_id : String
  agency_id : String
  route_short_name : String
  route_long_name : String
  route_type : Int
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct Trip {
  route_id : String
  service_id : String
  trip_id : String
  trip_headsign : String
  direction_id : Int // -1 when absent
  line : Int
}

///|
/// Times are seconds since service-day midnight and may exceed 24:00:00
/// (e.g. 25:10:00 belongs to the previous service day). -1 when absent.
#derive(Eq, Debug)
pub(all) struct StopTime {
  trip_id : String
  arrival_seconds : Int
  departure_seconds : Int
  stop_id : String
  stop_sequence : Int
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct ServiceDay {
  service_id : String
  monday : Bool
  tuesday : Bool
  wednesday : Bool
  thursday : Bool
  friday : Bool
  saturday : Bool
  sunday : Bool
  start_date : Date
  end_date : Date
  line : Int
}

///|
/// exception_type: 1 = service added, 2 = service removed.
#derive(Eq, Debug)
pub(all) struct ServiceException {
  service_id : String
  date : Date
  exception_type : Int
  line : Int
}

///|
/// Frequency-based service: departures every `headway_secs` between
/// start_time and end_time (seconds since service-day midnight).
/// exact_times: 0 = frequency-based, 1 = schedule-based.
#derive(Eq, Debug)
pub(all) struct Frequency {
  trip_id : String
  start_seconds : Int
  end_seconds : Int
  headway_secs : Int
  exact_times : Int
  line : Int
}

///|
#derive(Eq, Debug)
pub(all) struct Feed {
  agencies : Array[Agency]
  stops : Array[Stop]
  routes : Array[Route]
  trips : Array[Trip]
  stop_times : Array[StopTime]
  calendar : Array[ServiceDay]
  calendar_dates : Array[ServiceException]
  frequencies : Array[Frequency]
}

///|
pub fn Feed::empty() -> Feed {
  {
    agencies: [],
    stops: [],
    routes: [],
    trips: [],
    stop_times: [],
    calendar: [],
    calendar_dates: [],
    frequencies: [],
  }
}

///|
#derive(Eq, Debug)
pub(all) struct Departure {
  trip_id : String
  route_id : String
  headsign : String
  stop_id : String
  /// Seconds since the *query* day's midnight; may be negative for a
  /// previous-service-day trip still running after midnight, and may
  /// exceed 86400 when the next departure is on the following day.
  departure_seconds : Int
  service_date : Date
}

///|
pub fn Date::make(year : Int, month : Int, day : Int) -> Date {
  { year, month, day }
}
