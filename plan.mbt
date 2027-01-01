///|
/// Single-transfer itinerary planning over exact-time service.
///
/// plan_trip answers "how do I get from A to B" with direct rides and
/// one-transfer combinations, earliest arrival first. Only exact
/// times can be planned against, so frequency-based service
/// (frequencies.txt exact_times=0, headway only) is excluded here;
/// query it with frequency_windows. Schedule-based frequency service
/// (exact_times=1) is expanded into its exact trip instances.

///|
/// One ride on one trip instance, from boarding to alighting.
#derive(Eq, Debug)
pub(all) struct Leg {
  trip_id : String
  route_id : String
  headsign : String
  from_stop_id : String
  to_stop_id : String
  /// Seconds since the query day's midnight.
  departure_seconds : Int32
  arrival_seconds : Int32
  service_date : Date
}

///|
/// A complete itinerary: one leg (direct) or two legs (one transfer).
#derive(Eq, Debug)
pub(all) struct Itinerary {
  legs : Array[Leg]
  departure_seconds : Int32
  arrival_seconds : Int32
  transfers : Int32
}

///|
/// One concrete run of a trip on one service day: its stop times
/// shifted to query-day seconds.
struct TripInstance {
  trip : Trip
  service_date : Date
  stops : Array[(String, Int32, Int32)] // (stop_id, arrival, departure)
}

///|
fn trip_instances(feed : Feed, date : Date) -> Array[TripInstance] {
  let trips : Map[String, Trip] = Map([])
  for t in feed.trips {
    trips.set(t.trip_id, t)
  }
  let stops_by_trip : Map[String, Array[StopTime]] = Map([])
  for st in feed.stop_times {
    match stops_by_trip.get(st.trip_id) {
      Some(list) => list.push(st)
      None => stops_by_trip.set(st.trip_id, [st])
    }
  }
  let freq_by_trip : Map[String, Array[Frequency]] = Map([])
  for f in feed.frequencies {
    match freq_by_trip.get(f.trip_id) {
      Some(list) => list.push(f)
      None => freq_by_trip.set(f.trip_id, [f])
    }
  }
  let out : Array[TripInstance] = []
  for offset in [-1, 0, 1] {
    let service_date = add_days(date, offset)
    let day_shift = offset * 86400
    for trip in feed.trips {
      if !service_active(feed, trip.service_id, service_date) {
        continue
      }
      let sts = match stops_by_trip.get(trip.trip_id) {
        Some(list) => list.copy()
        None => continue
      }
      sts.sort_by(fn(a, b) { a.stop_sequence - b.stop_sequence })
      // Template first departure, for frequency offsets.
      let mut first_dep = -1
      for st in sts {
        let dep = if st.departure_seconds >= 0 {
          st.departure_seconds
        } else {
          st.arrival_seconds
        }
        if dep >= 0 && (first_dep < 0 || dep < first_dep) {
          first_dep = dep
        }
      }
      if first_dep < 0 {
        continue
      }
      // Instance start offsets relative to the template times.
      let starts : Array[Int32] = []
      match freq_by_trip.get(trip.trip_id) {
        Some(freqs) =>
          for f in freqs {
            // exact_times=0 has no exact times to plan against.
            if f.exact_times != 1 || f.headway_secs <= 0 {
              continue
            }
            let mut start = f.start_seconds
            while start < f.end_seconds {
              starts.push(start - first_dep)
              start = start + f.headway_secs
            }
          }
        None => starts.push(0)
      }
      for shift in starts {
        let stops : Array[(String, Int32, Int32)] = []
        for st in sts {
          let arr = if st.arrival_seconds >= 0 {
            st.arrival_seconds + shift + day_shift
          } else {
            -1
          }
          let dep = if st.departure_seconds >= 0 {
            st.departure_seconds + shift + day_shift
          } else {
            arr
          }
          stops.push((st.stop_id, arr, dep))
        }
        out.push({ trip, service_date, stops, })
      }
    }
  }
  out
}

///|
/// All rides on `instances` boarding at `from_stop_id` at/after
/// `after_seconds`, alighting at any later stop on the same instance.
fn rides_from(
  instances : Array[TripInstance],
  from_stop_id : String,
  after_seconds : Int32,
) -> Array[Leg] {
  let out : Array[Leg] = []
  for inst in instances {
    for i in 0..<inst.stops.length() {
      let (stop_id, _, dep) = inst.stops[i]
      if stop_id != from_stop_id || dep < after_seconds {
        continue
      }
      for j in (i + 1)..<inst.stops.length() {
        let (to_stop_id, arr, _) = inst.stops[j]
        if arr < 0 {
          continue
        }
        out.push({
          trip_id: inst.trip.trip_id,
          route_id: inst.trip.route_id,
          headsign: inst.trip.trip_headsign,
          from_stop_id,
          to_stop_id,
          departure_seconds: dep,
          arrival_seconds: arr,
          service_date: inst.service_date,
        })
      }
    }
  }
  out
}

///|
/// Plan from `from_stop_id` to `to_stop_id` on `date`, departing
/// at/after `after_seconds` (seconds since the query day's midnight).
/// Returns direct and one-transfer itineraries, earliest arrival
/// first (ties: fewer transfers, then later departure), at most
/// `limit`. A transfer needs `min_transfer_seconds` between arrival
/// and the next departure at the same stop.
pub fn plan_trip(
  feed : Feed,
  from_stop_id : String,
  to_stop_id : String,
  date : Date,
  after_seconds : Int32,
  limit~ : Int32 = 3,
  min_transfer_seconds~ : Int32 = 180,
) -> Array[Itinerary] {
  let out : Array[Itinerary] = []
  if limit <= 0 || from_stop_id == to_stop_id {
    return out
  }
  let instances = trip_instances(feed, date)
  let first_legs = rides_from(instances, from_stop_id, after_seconds)
  for leg in first_legs {
    if leg.to_stop_id == to_stop_id {
      out.push({
        legs: [leg],
        departure_seconds: leg.departure_seconds,
        arrival_seconds: leg.arrival_seconds,
        transfers: 0,
      })
    }
  }
  // One transfer: ride to an intermediate stop, then ride onward.
  // Intermediate stops come from the first legs themselves.
  let seen_transfer_stops : Map[String, Bool] = Map([])
  for leg1 in first_legs {
    let x = leg1.to_stop_id
    if x == to_stop_id || x == from_stop_id {
      continue
    }
    if seen_transfer_stops.get(x) is Some(_) {
      continue
    }
    seen_transfer_stops.set(x, true)
    // Second legs boarding at x; earliest feasible connection per
    // first leg is chosen below by the arrival sort.
    let second_legs = rides_from(instances, x, after_seconds)
    for l1 in first_legs {
      if l1.to_stop_id != x {
        continue
      }
      for leg2 in second_legs {
        if leg2.to_stop_id != to_stop_id {
          continue
        }
        if leg2.departure_seconds < l1.arrival_seconds + min_transfer_seconds {
          continue
        }
        // Staying on the same trip instance is a direct ride, which
        // is already covered; do not report it as a transfer.
        if leg2.trip_id == l1.trip_id &&
          leg2.service_date == l1.service_date &&
          leg2.departure_seconds >= l1.departure_seconds {
          continue
        }
        out.push({
          legs: [l1, leg2],
          departure_seconds: l1.departure_seconds,
          arrival_seconds: leg2.arrival_seconds,
          transfers: 1,
        })
      }
    }
  }
  out.sort_by(fn(a, b) {
    if a.arrival_seconds != b.arrival_seconds {
      a.arrival_seconds - b.arrival_seconds
    } else if a.transfers != b.transfers {
      a.transfers - b.transfers
    } else {
      b.departure_seconds - a.departure_seconds
    }
  })
  // Drop exact duplicates (same legs), keep the best `limit`.
  let deduped : Array[Itinerary] = []
  for it in out {
    let mut dup = false
    for kept in deduped {
      if kept.legs.length() == it.legs.length() &&
        kept.departure_seconds == it.departure_seconds &&
        kept.arrival_seconds == it.arrival_seconds &&
        kept.legs[0].trip_id == it.legs[0].trip_id {
        dup = true
      }
    }
    if !dup {
      deduped.push(it)
    }
    if deduped.length() >= limit {
      break
    }
  }
  deduped
}
