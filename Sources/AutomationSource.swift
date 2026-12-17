import AppKit
import Carbon
import Foundation

enum AutomationContext: String, Codable, Sendable {
    case application
    case item
}

struct AutomationProperty: Codable, Equatable, Sendable {
    let code: String
    let context: AutomationContext?

    init(code: String, context: AutomationContext? = nil) {
        self.code = code
        self.context = context
    }
}

struct AutomationContainerStep: Codable, Equatable, Sendable {
    let property: String?
    let classCode: String?
    let index: Int?

    init(property: String) {
        self.property = property
        classCode = nil
        index = nil
    }

    init(classCode: String, index: Int) {
        property = nil
        self.classCode = classCode
        self.index = index
    }

    fileprivate func validate(pathIndex: Int) throws {
        switch (property, classCode, index) {
        case let (.some(property), nil, nil):
            try AutomationSourceConfiguration.validateFourCharacterCode(
                property,
                field: "containerPath[\(pathIndex)].property"
            )
        case let (nil, .some(classCode), .some(index)):
            try AutomationSourceConfiguration.validateFourCharacterCode(
                classCode,
                field: "containerPath[\(pathIndex)].classCode"
            )
            guard index > 0, index <= Int(Int32.max) else {
                throw AutomationSourceError.invalidConfiguration(
                    "containerPath[\(pathIndex)].index must be a positive 1-based index."
                )
            }
        default:
            throw AutomationSourceError.invalidConfiguration(
                "containerPath[\(pathIndex)] must contain either property or classCode and index."
            )
        }
    }
}

struct AutomationState: Codable, Equatable, Sendable {
    let property: AutomationProperty
    let activeValues: [String]
    let idleValues: [String]?

    init(property: AutomationProperty, activeValues: [String], idleValues: [String]? = nil) {
        self.property = property
        self.activeValues = activeValues
        self.idleValues = idleValues
    }
}

struct AutomationSourceConfiguration: Codable, Equatable, Sendable {
    let bundleIdentifier: String
    let fieldContainer: String?
    let containerPath: [AutomationContainerStep]?
    let fields: [String: AutomationProperty]
    let state: AutomationState?
    let duration: AutomationProperty?
    let position: AutomationProperty?

    init(
        bundleIdentifier: String,
        fieldContainer: String? = nil,
        containerPath: [AutomationContainerStep]? = nil,
        fields: [String: AutomationProperty],
        state: AutomationState? = nil,
        duration: AutomationProperty? = nil,
        position: AutomationProperty? = nil
    ) {
        self.bundleIdentifier = bundleIdentifier
        self.fieldContainer = fieldContainer
        self.containerPath = containerPath
        self.fields = fields
        self.state = state
        self.duration = duration
        self.position = position
    }

    func validate() throws {
        guard Self.isValidBundleIdentifier(bundleIdentifier) else {
            throw AutomationSourceError.invalidConfiguration("bundleIdentifier must be a reverse-DNS bundle identifier.")
        }
        guard fieldContainer == nil || containerPath == nil else {
            throw AutomationSourceError.invalidConfiguration("Use fieldContainer or containerPath, not both.")
        }
        if let fieldContainer {
            try Self.validateFourCharacterCode(fieldContainer, field: "fieldContainer")
        }
        if let containerPath {
            guard !containerPath.isEmpty, containerPath.count <= 8 else {
                throw AutomationSourceError.invalidConfiguration("containerPath must contain between 1 and 8 steps.")
            }
            for (index, step) in containerPath.enumerated() {
                try step.validate(pathIndex: index)
            }
        }
        let hasItemContainer = fieldContainer != nil || containerPath != nil

        for (name, property) in fields {
            guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AutomationSourceError.invalidConfiguration("Field names must not be empty.")
            }
            try Self.validate(property, field: "fields.\(name)", hasItemContainer: hasItemContainer)
        }
        if let state {
            try Self.validate(state.property, field: "state.property", hasItemContainer: hasItemContainer)
            guard !state.activeValues.isEmpty,
                  state.activeValues.allSatisfy({ !$0.isEmpty }),
                  state.idleValues?.allSatisfy({ !$0.isEmpty }) ?? true else {
                throw AutomationSourceError.invalidConfiguration("State values must not be empty.")
            }
        }
        if let duration { try Self.validate(duration, field: "duration", hasItemContainer: hasItemContainer) }
        if let position { try Self.validate(position, field: "position", hasItemContainer: hasItemContainer) }
    }

    private static func validate(
        _ property: AutomationProperty,
        field: String,
        hasItemContainer: Bool
    ) throws {
        try validateFourCharacterCode(property.code, field: "\(field).code")
        if property.context == .item, !hasItemContainer {
            throw AutomationSourceError.invalidConfiguration("\(field) uses item context but no item container is configured.")
        }
    }

    fileprivate static func validateFourCharacterCode(_ value: String, field: String) throws {
        let bytes = Array(value.utf8)
        guard bytes.count == 4, bytes.allSatisfy({ (0x20...0x7E).contains($0) }) else {
            throw AutomationSourceError.invalidConfiguration("\(field) must be a four-character ASCII Apple Event code.")
        }
    }

    private static func isValidBundleIdentifier(_ value: String) -> Bool {
        let components = value.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count >= 2 else { return false }
        return components.allSatisfy { component in
            guard let first = component.first, let last = component.last,
                  first != "-", last != "-" else { return false }
            return component.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }
}

struct LivePresenceSnapshot: Sendable {
    let values: [String: String]
    let duration: TimeInterval?
    let position: TimeInterval?
    let isActive: Bool
    let startedAt: TimeInterval?

    init(
        values: [String: String],
        duration: TimeInterval?,
        position: TimeInterval?,
        isActive: Bool,
        startedAt: TimeInterval? = nil
    ) {
        self.values = values
        self.duration = duration
        self.position = position
        self.isActive = isActive
        self.startedAt = startedAt
    }
}

enum AutomationSourceError: LocalizedError, Equatable, Sendable {
    case invalidConfiguration(String)
    case permissionDenied
    case requestTimedOut
    case targetClosed
    case noCurrentItem
    case requestFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message):
            message
        case .permissionDenied:
            "Allow this app to automate the selected application in System Settings → Privacy & Security → Automation."
        case .requestTimedOut:
            "The selected application did not respond to the Apple Event in time."
        case .targetClosed:
            "The selected application closed before it could be read."
        case .noCurrentItem:
            "The configured Apple Event property has no current item."
        case .requestFailed(let message):
            "Could not read application properties. \(message)"
        }
    }
}

actor AutomationSourceReader {
    private static let requestTimeout: TimeInterval = 3

    func snapshot(for configuration: AutomationSourceConfiguration) async throws -> LivePresenceSnapshot? {
        try configuration.validate()
        guard let application = NSRunningApplication
            .runningApplications(withBundleIdentifier: configuration.bundleIdentifier)
            .first(where: { !$0.isTerminated }) else {
            return nil
        }

        let processIdentifier = application.processIdentifier
        do {
            return try await Task.detached(priority: .utility) {
                do {
                    return try Self.readSnapshot(
                        for: configuration,
                        processIdentifier: processIdentifier
                    )
                } catch AutomationSourceError.targetClosed {
                    return nil
                }
            }.value
        } catch AutomationSourceError.targetClosed {
            return nil
        }
    }

    private static func readSnapshot(
        for configuration: AutomationSourceConfiguration,
        processIdentifier: pid_t
    ) throws -> LivePresenceSnapshot? {
        let applicationContainer = NSAppleEventDescriptor.null()
        var itemContainer: NSAppleEventDescriptor?

        if let containerPath = configuration.containerPath {
            itemContainer = try resolveContainerPath(
                containerPath,
                from: applicationContainer,
                processIdentifier: processIdentifier
            )
            guard itemContainer != nil else { return nil }
        } else if let fieldContainer = configuration.fieldContainer {
            do {
                let item = try getProperty(
                    fieldContainer,
                    in: applicationContainer,
                    processIdentifier: processIdentifier
                )
                guard item.descriptorType != typeNull else { return nil }
            } catch AutomationSourceError.noCurrentItem {
                return nil
            }
            itemContainer = try propertySpecifier(fieldContainer, in: applicationContainer)
        }

        var stateValue: String?
        var isActive = true
        if let state = configuration.state {
            let descriptor = try getProperty(
                state.property.code,
                in: container(
                    for: state.property,
                    application: applicationContainer,
                    item: itemContainer,
                    configuration: configuration
                ),
                processIdentifier: processIdentifier
            )
            stateValue = try stateString(from: descriptor)
            if let stateValue, state.idleValues?.contains(stateValue) == true {
                return nil
            }
            isActive = stateValue.map(state.activeValues.contains) ?? false
        }

        var values: [String: String] = [:]
        for (name, property) in configuration.fields.sorted(by: { $0.key < $1.key }) {
            let descriptor = try getProperty(
                property.code,
                in: container(
                    for: property,
                    application: applicationContainer,
                    item: itemContainer,
                    configuration: configuration
                ),
                processIdentifier: processIdentifier
            )
            if let value = descriptor.stringValue {
                values[name] = value
            }
        }

        let duration = try readNumber(
            configuration.duration,
            application: applicationContainer,
            item: itemContainer,
            configuration: configuration,
            processIdentifier: processIdentifier
        )
        let position = try readNumber(
            configuration.position,
            application: applicationContainer,
            item: itemContainer,
            configuration: configuration,
            processIdentifier: processIdentifier
        )

        return LivePresenceSnapshot(
            values: values,
            duration: duration,
            position: position,
            isActive: isActive,
            startedAt: position.map { Date.now.timeIntervalSince1970 - $0 }
        )
    }

    private static func container(
        for property: AutomationProperty,
        application: NSAppleEventDescriptor,
        item: NSAppleEventDescriptor?,
        configuration: AutomationSourceConfiguration
    ) throws -> NSAppleEventDescriptor {
        let hasItemContainer = configuration.fieldContainer != nil || configuration.containerPath != nil
        let context = property.context ?? (hasItemContainer ? .item : .application)
        switch context {
        case .application:
            return application
        case .item:
            guard let item else {
                throw AutomationSourceError.invalidConfiguration("An item-context property requires a configured item container.")
            }
            return item
        }
    }

    private static func resolveContainerPath(
        _ path: [AutomationContainerStep],
        from application: NSAppleEventDescriptor,
        processIdentifier: pid_t
    ) throws -> NSAppleEventDescriptor? {
        var parent = application
        for step in path {
            let child: NSAppleEventDescriptor
            if let property = step.property {
                child = try propertySpecifier(property, in: parent)
            } else if let classCode = step.classCode, let index = step.index {
                child = try absoluteSelectionSpecifier(classCode, index: index, in: parent)
            } else {
                throw AutomationSourceError.invalidConfiguration("A container path step is incomplete.")
            }

            do {
                let value = try getObject(child, processIdentifier: processIdentifier)
                guard value.descriptorType != typeNull else { return nil }
            } catch AutomationSourceError.noCurrentItem {
                return nil
            }
            parent = child
        }
        return parent
    }

    private static func readNumber(
        _ property: AutomationProperty?,
        application: NSAppleEventDescriptor,
        item: NSAppleEventDescriptor?,
        configuration: AutomationSourceConfiguration,
        processIdentifier: pid_t
    ) throws -> TimeInterval? {
        guard let property else { return nil }
        let descriptor = try getProperty(
            property.code,
            in: container(
                for: property,
                application: application,
                item: item,
                configuration: configuration
            ),
            processIdentifier: processIdentifier
        )
        guard let number = descriptor.coerce(toDescriptorType: typeIEEE64BitFloatingPoint) else {
            throw AutomationSourceError.requestFailed("A configured duration or position property is not numeric.")
        }
        let value = number.doubleValue
        guard value.isFinite else {
            throw AutomationSourceError.requestFailed("A configured duration or position property is not finite.")
        }
        return max(0, value)
    }

    private static func stateString(from descriptor: NSAppleEventDescriptor) throws -> String {
        if descriptor.descriptorType == typeEnumerated {
            let code = descriptor.enumCodeValue
            let bytes: [UInt8] = [
                UInt8((code >> 24) & 0xFF),
                UInt8((code >> 16) & 0xFF),
                UInt8((code >> 8) & 0xFF),
                UInt8(code & 0xFF)
            ]
            guard let value = String(bytes: bytes, encoding: .ascii) else {
                throw AutomationSourceError.requestFailed("The configured state property returned an invalid enum value.")
            }
            return value
        }
        guard let value = descriptor.stringValue else {
            throw AutomationSourceError.requestFailed("The configured state property returned neither text nor an enum value.")
        }
        return value
    }

    private static func getProperty(
        _ property: String,
        in container: NSAppleEventDescriptor,
        processIdentifier: pid_t
    ) throws -> NSAppleEventDescriptor {
        try getObject(
            propertySpecifier(property, in: container),
            processIdentifier: processIdentifier
        )
    }

    private static func getObject(
        _ objectSpecifier: NSAppleEventDescriptor,
        processIdentifier: pid_t
    ) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor.appleEvent(
            withEventClass: AEEventClass(kAECoreSuite),
            eventID: AEEventID(kAEGetData),
            targetDescriptor: NSAppleEventDescriptor(processIdentifier: processIdentifier),
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(
            objectSpecifier,
            forKeyword: AEKeyword(keyDirectObject)
        )

        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(
                options: NSAppleEventDescriptor.SendOptions(
                    rawValue: UInt(kAEWaitReply | kAECanInteract)
                ),
                timeout: requestTimeout
            )
        } catch let error as NSError where error.code == -1743 {
            throw AutomationSourceError.permissionDenied
        } catch let error as NSError where error.code == -1712 {
            throw AutomationSourceError.requestTimedOut
        } catch let error as NSError where error.code == -1719 {
            throw AutomationSourceError.noCurrentItem
        } catch let error as NSError where error.code == -1728 {
            throw AutomationSourceError.noCurrentItem
        } catch let error as NSError where error.code == -600 {
            throw AutomationSourceError.targetClosed
        } catch {
            throw AutomationSourceError.requestFailed(error.localizedDescription)
        }

        if let errorNumber = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber)) {
            switch errorNumber.int32Value {
            case -1743:
                throw AutomationSourceError.permissionDenied
            case -1712:
                throw AutomationSourceError.requestTimedOut
            case -1719:
                throw AutomationSourceError.noCurrentItem
            case -1728:
                throw AutomationSourceError.noCurrentItem
            case -600:
                throw AutomationSourceError.targetClosed
            default:
                let message = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorString))?.stringValue
                    ?? "Apple Event error \(errorNumber.int32Value)."
                throw AutomationSourceError.requestFailed(message)
            }
        }

        guard let value = reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)) else {
            throw AutomationSourceError.requestFailed("The selected application returned no property value.")
        }
        return value
    }

    private static func absoluteSelectionSpecifier(
        _ classCode: String,
        index: Int,
        in container: NSAppleEventDescriptor
    ) throws -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor(recordDescriptor: ())
        record.setDescriptor(
            NSAppleEventDescriptor(typeCode: fourCharacterCode(classCode)),
            forKeyword: AEKeyword(keyAEDesiredClass)
        )
        record.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        record.setDescriptor(
            NSAppleEventDescriptor(enumCode: OSType(formAbsolutePosition)),
            forKeyword: AEKeyword(keyAEKeyForm)
        )
        record.setDescriptor(
            NSAppleEventDescriptor(int32: Int32(index)),
            forKeyword: AEKeyword(keyAEKeyData)
        )

        guard let specifier = record.coerce(toDescriptorType: typeObjectSpecifier) else {
            throw AutomationSourceError.requestFailed("Could not create an Apple Event selection specifier.")
        }
        return specifier
    }

    private static func propertySpecifier(
        _ property: String,
        in container: NSAppleEventDescriptor
    ) throws -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor(recordDescriptor: ())
        record.setDescriptor(
            NSAppleEventDescriptor(typeCode: fourCharacterCode("prop")),
            forKeyword: AEKeyword(keyAEDesiredClass)
        )
        record.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        record.setDescriptor(
            NSAppleEventDescriptor(enumCode: OSType(formPropertyID)),
            forKeyword: AEKeyword(keyAEKeyForm)
        )
        record.setDescriptor(
            NSAppleEventDescriptor(typeCode: fourCharacterCode(property)),
            forKeyword: AEKeyword(keyAEKeyData)
        )

        guard let specifier = record.coerce(toDescriptorType: typeObjectSpecifier) else {
            throw AutomationSourceError.requestFailed("Could not create an Apple Event property specifier.")
        }
        return specifier
    }

    private static func fourCharacterCode(_ value: String) -> OSType {
        value.utf8.reduce(0) { ($0 << 8) | OSType($1) }
    }
}
