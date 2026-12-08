//
//  WriteCsvFile.swift
//  Meshtastic
//
//  Copyright(c) Garth Vander Houwen 7/15/22.
//

import SwiftUI
import OSLog

// Helper to format NSNumber for CSV (Swift 5.9 / iOS 15 compatible)
private func formatNumber(_ number: NSNumber?) -> String {
	guard let number = number else { return "" }
	return number.stringValue
}

private func formatDate(_ date: Date?) -> String {
	guard let date = date else { return "" }
	let formatter = DateFormatter()
	formatter.locale = Locale(identifier: "en_US_POSIX")
	formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
	return formatter.string(from: date)
}

func telemetryToCsvFile<S: Sequence>(telemetry: S, metricsType: Int) -> String where S.Element == TelemetryEntity {
	var csvString: String = ""
	if metricsType == 0 {
		// Create Device Metrics Header
		csvString = "\("battery.level".localized), \("Voltage".localized), \("Channel Utilization".localized), \("airtime".localized), \("Uptime".localized), \("Timestamp".localized)"
		for dm in telemetry where dm.metricsType == 0 {
			csvString += "\n"
			csvString += formatNumber(dm.batteryLevel)
			csvString += ", "
			csvString += formatNumber(dm.voltage)
			csvString += ", "
			csvString += formatNumber(dm.channelUtilization)
			csvString += ", "
			csvString += formatNumber(dm.airUtilTx)
			csvString += ", "
			csvString += formatNumber(dm.uptimeSeconds)
			csvString += ", "
			csvString += formatDate(dm.time)
		}
	} else if metricsType == 1 {
		// Create Environment Telemetry Header
		csvString = "Temperature, Relative Humidity, Barometric Pressure, Indoor Air Quality, Gas Resistance, \("Timestamp".localized)"
		for dm in telemetry where dm.metricsType == 1 {
			csvString += "\n"
			csvString += formatNumber(dm.temperature)
			csvString += ", "
			csvString += formatNumber(dm.relativeHumidity)
			csvString += ", "
			csvString += formatNumber(dm.barometricPressure)
			csvString += ", "
			csvString += formatNumber(dm.iaq)
			csvString += ", "
			csvString += formatNumber(dm.gasResistance)
			csvString += ", "
			csvString += formatDate(dm.time)
		}
	} else if metricsType == 2 {
		// Create Power Metrics Header
		csvString = "Channel 1 Voltage, Channel 1 Current, Channel 2 Voltage, Channel 2 Current, Channel 3 Voltage, Channel 3 Current, \("Timestamp".localized)"
		for dm in telemetry where dm.metricsType == 2 {
			csvString += "\n"
			csvString += formatNumber(dm.powerCh1Voltage)
			csvString += ", "
			csvString += formatNumber(dm.powerCh1Current)
			csvString += ", "
			csvString += formatNumber(dm.powerCh2Voltage)
			csvString += ", "
			csvString += formatNumber(dm.powerCh2Current)
			csvString += ", "
			csvString += formatNumber(dm.powerCh3Voltage)
			csvString += ", "
			csvString += formatNumber(dm.powerCh3Current)
			csvString += ", "
			csvString += formatDate(dm.time)
		}
	} else if metricsType == 3 {
		// Create Air Quality Metrics Header (particulate matter, µg/m³)
		csvString = "PM1.0 Std, PM2.5 Std, PM10 Std, PM1.0 Env, PM2.5 Env, PM10 Env, \("Timestamp".localized)"
		for dm in telemetry where dm.metricsType == 3 {
			csvString += "\n"
			csvString += formatNumber(dm.pm10Standard)
			csvString += ", "
			csvString += formatNumber(dm.pm25Standard)
			csvString += ", "
			csvString += formatNumber(dm.pm100Standard)
			csvString += ", "
			csvString += formatNumber(dm.pm10Environmental)
			csvString += ", "
			csvString += formatNumber(dm.pm25Environmental)
			csvString += ", "
			csvString += formatNumber(dm.pm100Environmental)
			csvString += ", "
			csvString += formatDate(dm.time)
		}
	} else if metricsType == 4 {
		// Create Local Stats Header
		csvString = "Noise Floor, Uptime, Relayed, Canceled, Dupes, Packets Tx, Packets Rx, Bad Rx, Nodes Online, Total Nodes, \("Timestamp".localized)"
		for dm in telemetry where dm.metricsType == 4 {
			csvString += "\n"
			csvString += formatNumber(dm.noiseFloor)
			csvString += ", "
			csvString += formatNumber(dm.uptimeSeconds)
			csvString += ", "
			csvString += formatNumber(dm.numTxRelay as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numTxRelayCanceled as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numRxDupe as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numPacketsTx as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numPacketsRx as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numPacketsRxBad as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numOnlineNodes as NSNumber?)
			csvString += ", "
			csvString += formatNumber(dm.numTotalNodes as NSNumber?)
			csvString += ", "
			csvString += formatDate(dm.time)
		}
	}
	return csvString
}

func detectionsToCsv(detections: [MessageEntity]) -> String {
	var csvString: String = ""
	// Create Header
	csvString = "Detection event, \("Timestamp".localized)"
	for d in detections {
		csvString += "\n"
		csvString += d.messagePayload ?? "Detection"
		csvString += ", "
		csvString += formatDate(d.timestamp)
	}
	return csvString
}

func logToCsvFile(log: [OSLogEntryLog]) -> String {
	var csvString: String = ""
	// Create PAX Header
	csvString = "Process, Category, Level, Message, \("Timestamp".localized)"
	for l in log {
		csvString += "\n"
		csvString += String(l.process)
		csvString += ", "
		csvString += String(l.category)
		csvString += ", "
		csvString += String(l.level.description)
		csvString += ", "
		csvString += String(l.composedMessage)
		csvString += ", "
		csvString += formatDate(l.date)
	}
	return csvString
}

func paxToCsvFile(pax: [PaxCounterEntity]) -> String {
	var csvString: String = ""
	// Create PAX Header
	csvString = "BLE, WiFi, Total Pax, Uptime, \("Timestamp".localized)"
	for p in pax {
		csvString += "\n"
		csvString += String(p.ble)
		csvString += ", "
		csvString += String(p.wifi)
		csvString += ", "
		csvString += String(p.ble + p.wifi)
		csvString += ", "
		csvString += String(p.uptime)
		csvString += ", "
		csvString += p.time?.formatted(date: .numeric, time: .shortened).replacing(",", with: "") ?? ""
	}
	return csvString
}

func positionToCsvFile(positions: [PositionEntity]) -> String {
	var csvString: String = ""
	// Create Position Header
	csvString = "SeqNo, Latitude, Longitude, Altitude, Sats, Speed, Heading, SNR, \("Timestamp".localized)"
	for pos in positions {
		csvString += "\n"
		csvString += String(pos.seqNo)
		csvString += ", "
		csvString += String((pos.latitude ?? 0))
		csvString += ", "
		csvString += String(pos.longitude ?? 0)
		csvString += ", "
		csvString += String(pos.altitude)
		csvString += ", "
		csvString += String(pos.satsInView)
		csvString += ", "
		csvString += String(pos.speed)
		csvString += ", "
		csvString += String(pos.heading)
		csvString += ", "
		csvString += String(pos.snr)
		csvString += ", "
		csvString += pos.time?.formatted(date: .numeric, time: .shortened).replacing(",", with: "") ?? ""
	}
	return csvString
}

func routeToCsvFile(locations: [LocationEntity]) -> String {
	var csvString: String = ""
	// Create Position Header
	csvString = "Id, Latitude, Longitude, Altitude, Speed, Heading"
	for loc in locations {
		csvString += "\n"
		csvString += String(loc.id)
		csvString += ", "
		csvString += String((loc.latitude ?? 0))
		csvString += ", "
		csvString += String(loc.longitude ?? 0)
		csvString += ", "
		csvString += String(loc.altitude)
		csvString += ", "
		csvString += String(loc.speed)
		csvString += ", "
		csvString += String(loc.heading)
	}
	return csvString
}
