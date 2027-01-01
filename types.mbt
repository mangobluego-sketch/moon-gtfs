///|
/// A calendar date. `weekday` is derived, never stored, so it cannot drift.
#derive(Eq, Debug)
pub(all) struct Date {
  year : Int32
  month : Int32 // 1..12
  day : Int32 // 1..31
}

///|
/// One validation or parse finding. `line` is 1-based; 0 means "whole file".
#derive(Eq, Debug)
pub(all) struct Diagnostic {
  file : String
  line : Int32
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
  line : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct Stop {
  stop_id : String
  stop_name : String
  stop_lat : Double
  stop_lon : Double
  line : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct Route {
  route_id : String
  agency_id : String
  route_short_name : String
  route_long_name : String
  route_type : Int32
  line : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct Trip {
  route_id : String
  service_id : String
  trip_id : String
  trip_headsign : String
  direction_id : Int32 // -1 when absent
  line : Int32
}

///|
/// Times are seconds since service-day midnight and may exceed 24:00:00
/// (e.g. 25:10:00 belongs to the previous service day). -1 when absent.
#derive(Eq, Debug)
pub(all) struct StopTime {
  trip_id : String
  arrival_seconds : Int32
  departure_seconds : Int32
  stop_id : String
  stop_sequence : Int32
  line : Int32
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
  line : Int32
}

///|
/// exception_type: 1 = service added, 2 = service removed.
#derive(Eq, Debug)
pub(all) struct ServiceException {
  service_id : String
  date : Date
  exception_type : Int32
  line : Int32
}

///|
/// Frequency-based service: departures every `headway_secs` between
/// start_time and end_time (seconds since service-day midnight).
/// exact_times: 0 = frequency-based, 1 = schedule-based.
#derive(Eq, Debug)
pub(all) struct Frequency {
  trip_id : String
  start_seconds : Int32
  end_seconds : Int32
  headway_secs : Int32
  exact_times : Int32
  line : Int32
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
  departure_seconds : Int32
  service_date : Date
}

///|
/// A frequency-based service window at one stop (frequencies.txt with
/// exact_times=0). GTFS gives only the headway for such service, NOT
/// scheduled departure times, so this is deliberately a separate type
/// from Departure: callers must present it as "every headway_secs
/// between window_start and window_end", never as exact times.
/// Window bounds are seconds since the query day's midnight, offset to
/// this stop; window_end is exclusive.
#derive(Eq, Debug)
pub(all) struct FrequencyWindow {
  trip_id : String
  route_id : String
  headsign : String
  stop_id : String
  window_start_seconds : Int32
  window_end_seconds : Int32
  headway_secs : Int32
  service_date : Date
}

///|
pub fn Date::make(year : Int32, month : Int32, day : Int32) -> Date {
  { year, month, day, }
}
