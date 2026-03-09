# Diet-Track iOS App

A comprehensive iOS diet tracking application built with Swift and SwiftUI that uses AI-powered nutrition analysis to help users track their daily nutrient intake.

## Features

### 🎯 Core Features
- **AI-Powered Nutrition Analysis**: Uses OpenAI GPT-4o to analyze meal photos and extract detailed nutrient information
- **Live Camera Integration**: Built-in camera with real-time preview for capturing meal photos
- **Photo Gallery Support**: Import existing photos from your device
- **Comprehensive Nutrient Tracking**: Tracks macronutrients, vitamins, and minerals
- **User Profile Management**: Complete profile setup with age, sex, height, weight, and exercise level
- **Apple ID Integration**: Secure sign-in with Apple ID for data synchronization

### 📊 Analytics & Insights
- **Interactive Charts**: Visualize nutrient trends over time using SwiftUI Charts
- **Multiple Timeframes**: Daily, weekly, monthly, and yearly views
- **Status Indicators**: "Low", "Sufficient", or "High" status for each nutrient
- **Summary Statistics**: Average, total, and meal count analytics

### 📱 User Interface
- **Modern SwiftUI Design**: Clean, intuitive interface matching iOS design guidelines
- **Tab-Based Navigation**: Easy access to Camera, History, Insights, and Account
- **Responsive Layout**: Optimized for all iPhone screen sizes
- **Dark Mode Support**: Automatic adaptation to system appearance

### 🔒 Subscription & Limits
- **Free Trial**: 3-day free trial for new users
- **Monthly Subscription**: €9.99/month after trial
- **Daily Upload Limit**: 30 image uploads per day for free users
- **StoreKit 2 Integration**: Secure in-app purchase handling

## Technical Architecture

### 📁 Project Structure
```
diet-track/
├── Models/
│   ├── Meal.swift              # Core data models
│   └── UserProfile.swift       # User profile and preferences
├── Views/
│   ├── StartupView.swift       # App launch screen
│   ├── MainCameraView.swift    # Main camera interface
│   ├── MealPreviewView.swift   # Meal preview and upload
│   ├── HistoryView.swift       # Meal history and details
│   ├── InsightsView.swift      # Analytics and charts
│   ├── AccountView.swift       # User profile management
│   ├── MainTabView.swift       # Tab navigation
│   └── Components/
│       └── CameraView.swift    # Live camera component
├── Services/
│   ├── OpenAIService.swift     # AI nutrition analysis
│   └── SubscriptionManager.swift # In-app purchase handling
├── Managers/
│   └── DataManager.swift       # Data persistence and management
└── Assets/
    └── Assets.xcassets         # App icons and images
```

### 🛠 Technologies Used
- **SwiftUI**: Modern declarative UI framework
- **AVFoundation**: Camera and media handling
- **PhotosUI**: Photo library integration
- **Charts**: Data visualization (iOS 16+)
- **StoreKit 2**: In-app purchases and subscriptions
- **AuthenticationServices**: Apple ID sign-in
- **UserDefaults**: Local data persistence

## Setup Instructions

### Prerequisites
- Xcode 15.0 or later
- iOS 16.0+ deployment target
- Apple Developer Account (for device testing)
- OpenAI API key

### Installation

1. **Clone the repository**
   ```bash
   git clone <repository-url>
   cd diet-track
   ```

2. **Open in Xcode**
   ```bash
   open diet-track.xcodeproj
   ```

3. **Configure OpenAI API Key**
   - Open `Services/OpenAIService.swift`
   - Replace `"YOUR_OPENAI_API_KEY"` with your actual OpenAI API key
   - For production, use Keychain or .xcconfig files for secure storage

4. **Configure App Permissions**
   - The app requires camera and photo library permissions
   - These are already configured in `Info.plist`
   - Users will be prompted for permissions on first use

5. **Configure StoreKit (Optional)**
   - For testing in-app purchases, create a StoreKit configuration file
   - Add your subscription product ID: `diet_track_premium_monthly`
   - Set price to €9.99/month with 3-day trial

6. **Build and Run**
   - Select your target device or simulator
   - Press Cmd+R to build and run

### Configuration Files

#### OpenAI API Configuration
```swift
// In OpenAIService.swift
private let apiKey = "YOUR_OPENAI_API_KEY"
```

#### Subscription Configuration
```swift
// In SubscriptionManager.swift
private let subscriptionProductID = "diet_track_premium_monthly"
private let trialDays = 3
```

## Usage Guide

### First Launch
1. **Complete Profile Setup**: Enter age, sex, height, weight, and exercise level
2. **Sign in with Apple ID**: Optional but recommended for data sync
3. **Grant Permissions**: Allow camera and photo library access

### Taking Photos
1. **Open Camera Tab**: Tap the camera icon
2. **Take Photo**: Use the capture button or select from gallery
3. **Add Comment**: Optional description of your meal
4. **Upload & Analyze**: AI will analyze the photo and extract nutrients

### Viewing History
1. **Access History**: Tap the clock icon or History tab
2. **Browse Meals**: See all your uploaded meals in chronological order
3. **View Details**: Tap any meal to see complete nutrient breakdown

### Analyzing Insights
1. **Open Insights**: Tap the chart icon or Insights tab
2. **Select Nutrient**: Choose from macronutrients, vitamins, or minerals
3. **Choose Timeframe**: Daily, weekly, monthly, or yearly view
4. **Review Status**: See if your intake is low, sufficient, or high

### Managing Account
1. **Access Account**: Tap the person icon or Account tab
2. **Update Profile**: Modify your personal information
3. **Manage Subscription**: View and manage your subscription status

## API Integration

### OpenAI GPT-4o Integration
The app uses OpenAI's GPT-4o model for nutrition analysis:

```swift
// Example API request structure
{
  "model": "gpt-4o",
  "temperature": 0,
  "messages": [
    {
      "role": "system",
      "content": "You are a nutritionist. Given a photo of a meal, identify the food items and estimate the micronutrient content..."
    },
    {
      "role": "user", 
      "content": "What are the estimated micronutrient amounts in this plate? comments: [user comment]"
    }
  ],
  "tools": [{
    "type": "image_url",
    "image_url": "data:image/jpeg;base64,[base64 image]"
  }]
}
```

### Supported Nutrients
- **Macronutrients**: Protein, Carbohydrates, Fats, Calories
- **Vitamins**: A, B-complex, C, D, E, K
- **Minerals**: Iron, Calcium, Magnesium, Potassium, Zinc

## Data Privacy & Security

### Local Storage
- All meal data is stored locally on the device
- Images are saved in the app's documents directory
- User preferences stored in UserDefaults

### API Security
- OpenAI API key should be stored securely (Keychain recommended)
- Images are resized to 512px width before upload
- No personal data is sent to OpenAI beyond the meal image

### Apple ID Integration
- Uses Apple's Sign in with Apple for authentication
- Minimal data collection (name and email only)
- Secure token-based authentication

## Troubleshooting

### Common Issues

**Camera not working**
- Check camera permissions in Settings
- Ensure device has a camera
- Restart the app

**Photo analysis fails**
- Verify OpenAI API key is correct
- Check internet connection
- Ensure image is clear and contains food

**Subscription issues**
- Verify StoreKit configuration
- Check Apple Developer account status
- Test with StoreKit testing configuration

**App crashes on launch**
- Check iOS version compatibility
- Verify all required permissions
- Clean build folder and rebuild

### Debug Mode
Enable debug logging by adding this to your scheme:
```
Environment Variables:
- DEBUG_MODE = 1
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests if applicable
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For support and questions:
- Create an issue in the repository
- Check the troubleshooting section
- Review the API documentation

## Roadmap

### Planned Features
- [ ] Barcode scanning for packaged foods
- [ ] Meal planning and recipes
- [ ] Social sharing and community features
- [ ] Integration with health apps (HealthKit)
- [ ] Advanced analytics and recommendations
- [ ] Multiple language support
- [ ] Apple Watch companion app

### Performance Improvements
- [ ] Image caching and optimization
- [ ] Offline mode for viewing history
- [ ] Background data sync
- [ ] Reduced API calls through smart caching 