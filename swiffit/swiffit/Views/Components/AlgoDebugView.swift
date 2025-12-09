import SwiftUI
import Charts

struct AlgoDebugView: View {
    @ObservedObject var viewModel: FeedViewModel
    @State private var isExpanded: Bool = false
    @State private var selectedMetric: MetricType = .category
    
    enum MetricType: String, CaseIterable {
        case category = "Category"
        case brand = "Brand"
        case color = "Color"
        case gender = "Gender"
        case material = "Material"
        case occasion = "Occasion"
    }
    
    // Helper to prepare data for the chart
    private var chartData: [(key: String, weight: Double)] {
        let allWeights: [String: Double]
        
        switch selectedMetric {
        case .category: allWeights = viewModel.preferences.categoryWeights
        case .brand: allWeights = viewModel.preferences.brandWeights
        case .color: allWeights = viewModel.preferences.colorWeights
        case .gender: allWeights = viewModel.preferences.genderWeights
        case .material: allWeights = viewModel.preferences.materialWeights
        case .occasion: allWeights = viewModel.preferences.occasionWeights
        }
        
        // Filter out zero values and sort descending
        return allWeights
            .filter { abs($0.value) > 0.01 } // Ignore negligible weights (~0)
            .sorted { $0.value > $1.value }
            .map { (key: $0.key, weight: $0.value) }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header / Toggle
            HStack {
                Circle()
                    .fill(Color.green)
                    .frame(width: 8, height: 8)
                    .opacity(isAnimating ? 1.0 : 0.3)
                    .animation(.easeInOut(duration: 0.5).repeatForever(), value: isAnimating)
                
                Text("Algorithm Brain")
                    .font(.caption.bold())
                    .foregroundColor(.primary)
                
                Spacer()
                
                Button(action: { withAnimation(.spring()) { isExpanded.toggle() } }) {
                    Image(systemName: isExpanded ? "chevron.down.circle.fill" : "chevron.up.circle.fill")
                        .font(.title2)
                        .foregroundColor(.gray)
                }
            }
            
            if isExpanded {
                // Status Indicators
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Label("Last Action:", systemImage: "bolt.fill")
                        Text(viewModel.debugLastAction)
                            .bold()
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    
                    HStack {
                        Label("User Embedding:", systemImage: "brain.head.profile")
                        if viewModel.userEmbedding.isEmpty {
                            Text("Empty (Cold Start)")
                                .foregroundColor(.orange)
                        } else {
                            Text("Active (\(viewModel.userEmbedding.count) dims)")
                                .foregroundColor(.green)
                        }
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    
                    HStack {
                        Label("Decay Factor:", systemImage: "chart.line.downtrend.xyaxis")
                        Text("0.98 per Interaction")
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    
                    HStack {
                        Label("Noise Level:", systemImage: "die.face.5")
                        Text("0 - 10.0 Points")
                    }
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                .padding(.bottom, 4)
                
                Divider()
                
                // Metric Picker
                Picker("Metric", selection: $selectedMetric) {
                    ForEach(MetricType.allCases, id: \.self) { metric in
                        Text(metric.rawValue).tag(metric)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 4)
                
                // Chart
                if chartData.isEmpty {
                    Text("No active weights for \(selectedMetric.rawValue) yet...")
                        .font(.caption)
                        .foregroundColor(.gray)
                        .frame(height: 100)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    // Scrollable Chart Container
                    ScrollView(.vertical, showsIndicators: true) {
                        Chart(chartData, id: \.key) { item in
                            BarMark(
                                x: .value("Weight", item.weight),
                                y: .value("Key", item.key)
                            )
                            .foregroundStyle(item.weight >= 0 ? Color.blue.gradient : Color.red.gradient)
                            .annotation(position: .trailing) {
                                Text(String(format: "%.1f", item.weight))
                                    .font(.caption2)
                                    .foregroundColor(.gray)
                            }
                        }
                        // Dynamic height: 30pt per bar, but at least 200pt
                        .frame(height: max(200, CGFloat(chartData.count * 35)))
                        .padding(.trailing, 20) // Space for annotations
                    }
                    // Constrain the scroll view height so it doesn't take over the whole screen
                    // Max height 400pt or somewhat less than screen height
                    .frame(maxHeight: 400)
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial)
        .cornerRadius(16)
        .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
        .padding()
        .onAppear {
            startPulse()
        }
    }
    
    // Simple pulsing animation state
    @State private var isAnimating = false
    
    private func startPulse() {
        isAnimating = true
    }
}
