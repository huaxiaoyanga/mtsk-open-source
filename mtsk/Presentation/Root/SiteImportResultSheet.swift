//
//  SiteImportResultSheet.swift
//  mtsk
//
//  Extracted from RootView for better maintainability
//

import SwiftUI

struct SiteImportResultSheet: View {
    let report: SourceImportReport
    @Environment(\.dismiss) private var dismiss
    @State private var showOnlyFailures = true

    private var rows: [SourceValidationReport] {
        showOnlyFailures ? report.reports.filter { !$0.passed } : report.reports
    }

    var body: some View {
        CompatibleNavigationRoot {
            List {
                Section("汇总") {
                    summaryRow(String(localized: "总数"), "\(report.reports.count)")
                    summaryRow(String(localized: "新增"), "\(report.importedCount)")
                    summaryRow(String(localized: "更新"), "\(report.updatedCount)")
                    summaryRow(String(localized: "失败"), "\(report.failedCount)", tint: report.failedCount > 0 ? .red : .green)
                }

                Section("筛选") {
                    Toggle("仅显示失败项", isOn: $showOnlyFailures)
                }

                Section("明细（\(rows.count)）") {
                    if rows.isEmpty {
                        Text(showOnlyFailures ? String(localized: "本次无失败项") : String(localized: "暂无结果"))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(rows) { row in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(row.sourceAlias)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(row.passed ? String(localized: "通过") : String(localized: "失败"))
                                        .font(.caption)
                                        .foregroundStyle(row.passed ? .green : .red)
                                }
                                if let firstError = row.errors.first {
                                    Text("错误：\(firstError)")
                                        .font(.caption)
                                        .foregroundStyle(.red)
                                }
                                if let firstWarning = row.warnings.first {
                                    Text("警告：\(firstWarning)")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
            .inkScrollBackground()
            .navigationTitle("批量导入结果")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func summaryRow(_ title: String, _ value: String, tint: Color = .primary) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(tint)
                .monospacedDigit()
        }
    }
}
