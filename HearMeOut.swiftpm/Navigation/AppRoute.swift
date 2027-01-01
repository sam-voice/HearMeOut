import Observation
import SwiftUI

enum AppRoute: Hashable {
    case tutorial(TutorialType)
    case interviewMode
    case readingMode
}

@Observable
final class Router {
    var path = NavigationPath()

    func navigateToTutorial(_ type: TutorialType) {
        path.append(AppRoute.tutorial(type))
    }

    func completeTutorial(_ type: TutorialType) {
        switch type {
        case .readingTutorial:
            path.append(AppRoute.readingMode)
        case .interviewTutorial:
            path.append(AppRoute.interviewMode)
        }
    }
}

enum TutorialType: Hashable {
    case readingTutorial
    case interviewTutorial
}
