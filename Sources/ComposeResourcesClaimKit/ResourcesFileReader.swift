/// Reads the resource keys of the services in a compose file the answer shows, and returns what Compose 2.32.4 or
/// Engine 27.4 refused. A value that depends on the host (`cpus` above its CPU count) is left alone.
enum ResourcesFileReader {
    /// A service's keys, as dotted paths below the service (`deploy.resources.limits.memory`), with their values.
    typealias Keys = [String: String]

    static let memoryKeys = ["mem_limit", "mem_reservation", "memswap_limit", "deploy.resources.limits.memory",
                             "deploy.resources.reservations.memory"]
    static let cpuKeys = ["cpus", "deploy.resources.limits.cpus", "deploy.resources.reservations.cpus"]
    static let twins = [("mem_limit", "deploy.resources.limits.memory"), ("cpus", "deploy.resources.limits.cpus"),
                        ("pids_limit", "deploy.resources.limits.pids"),
                        ("mem_reservation", "deploy.resources.reservations.memory")]
    /// Docker's smallest memory limit: 6 MB.
    static let minimumMemory = 6 * 1024 * 1024

    static func problems(_ block: AnswerBlock) -> [ResourcesProblem] {
        services(block).flatMap(problems(in:))
    }

    static func problems(in keys: Keys) -> [ResourcesProblem] {
        var found: [ResourcesProblem] = []
        for key in memoryKeys + cpuKeys + ["pids_limit", "deploy.resources.limits.pids"] {
            guard let value = keys[key], !valid(key, value) else { continue }
            found.append(.invalidValue(key: key, value: value))
        }
        for (key, deployKey) in twins {
            guard let local = keys[key], let deploy = keys[deployKey],
                  let left = number(key, local), let right = number(deployKey, deploy), left != right else { continue }
            found.append(.distinctValues(key: key, deployKey: deployKey))
        }
        let limit = (keys["mem_limit"] ?? keys["deploy.resources.limits.memory"]).flatMap(Units.bytes)
        let reservation = (keys["mem_reservation"] ?? keys["deploy.resources.reservations.memory"]).flatMap(Units.bytes)
        if let swap = keys["memswap_limit"], Units.unquoted(swap) != "-1", let swapBytes = Units.bytes(swap) {
            if let limit {
                if swapBytes < limit { found.append(.swapBelowLimit) }
            } else {
                found.append(.swapWithoutLimit)
            }
        }
        if let limit, let reservation, reservation > limit { found.append(.reservationAboveLimit) }
        if let limit, limit > 0, limit < minimumMemory { found.append(.memoryBelowMinimum) }
        if keys.keys.contains(where: { $0.hasPrefix("deploy.resources.reservations.devices") }),
           keys["deploy.resources.reservations.devices.capabilities"] == nil {
            found.append(.deviceWithoutCapabilities)
        }
        return found
    }

    static func valid(_ key: String, _ value: String) -> Bool {
        if key.hasPrefix("deploy."), key.hasSuffix(".memory"), Units.isBareNumber(value) { return false }
        if key == "memswap_limit", Units.unquoted(value) == "-1" { return true }
        return number(key, value) != nil
    }

    static func number(_ key: String, _ value: String) -> Double? {
        if memoryKeys.contains(key) { return Units.bytes(value).map(Double.init) }
        if cpuKeys.contains(key) { return Units.cpus(value) }
        return Int(Units.unquoted(value)).map(Double.init)
    }

    /// Each service under a top-level `services:`, as its dotted key paths. List items count as keys of their list
    /// (`- capabilities: [gpu]` under `devices:` is `...devices.capabilities`).
    static func services(_ block: AnswerBlock) -> [Keys] {
        guard block.lines.contains(where: { $0.hasPrefix("services:") }) else { return [] }
        var services: [String: Keys] = [:]
        var order: [String] = []
        var stack: [(indent: Int, key: String)] = []
        for line in block.lines {
            let text = line.trimmed
            guard !text.isEmpty, !text.hasPrefix("#") else { continue }
            var indent = line.prefix { $0 == " " }.count
            var item = text
            if item.hasPrefix("- ") {
                item = String(item.dropFirst(2)).trimmed
                indent += 2
            }
            guard let (key, value) = pair(item) else { continue }
            while let last = stack.last, last.indent >= indent { stack.removeLast() }
            stack.append((indent, key))
            let path = stack.map(\.key)
            guard path.count >= 2, path[0] == "services", indent > 0 else { continue }
            let service = path[1]
            if services[service] == nil {
                services[service] = [:]
                order.append(service)
            }
            guard path.count >= 3 else { continue }
            services[service]?[path.dropFirst(2).joined(separator: ".")] = value
        }
        return order.compactMap { services[$0] }
    }

    /// `key: value` (the value may be empty); `nil` for a line without a plain key.
    static func pair(_ text: String) -> (String, String)? {
        guard let colon = text.firstIndex(of: ":") else { return nil }
        let key = String(text[..<colon])
        let after = text[text.index(after: colon)...]
        guard !key.isEmpty, key.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" || $0 == "." }),
              after.isEmpty || after.hasPrefix(" ") else { return nil }
        var value = after.trimmed
        if let hash = value.range(of: " #") { value = value[..<hash.lowerBound].trimmed }
        return (key, value)
    }
}
