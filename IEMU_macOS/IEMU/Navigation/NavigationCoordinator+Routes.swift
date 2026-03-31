//
//  NavigationCoordinator+Routes.swift
//  ImmoSnap
//
//  Created by Moose  on 24.01.26.
//

// MARK: - Navigation Stack Functions
extension NavigationCoordinator {
    private func push<Route: Hashable>(
        to screen: Route,
        routes: inout [Route]
    ) {
        guard !routes.contains(screen) else { return }
        print("Pushing route:", screen)
        routes.append(screen)
    }

    private func goBack<Route>(
        routes: inout [Route]
    ) {
        _ = routes.popLast()
    }

    private func reset<Route>(
        routes: inout [Route]
    ) {
        print("did reset")
        routes = []
    }

    private func replace<Route>(
        stack: [Route],
        routes: inout [Route]
    ) {
        routes = stack
    }
}

// MARK: - Todos navigation
extension NavigationCoordinator {

    func pushTodo(_ route: MeasurementRoute) {
        push(to: route, routes: &measurementPath)
    }

    func popTodo() {
        goBack(routes: &measurementPath)
    }

    func resetTodos() {
        reset(routes: &measurementPath)
    }

    func replaceTodos(with stack: [MeasurementRoute]) {
        replace(stack: stack, routes: &measurementPath)
    }
}

// MARK: - Real Estate navigation
extension NavigationCoordinator {

    func pushRealEstate(_ route: DataRoute) {
        push(to: route, routes: &dataPath)
    }

    func popRealEstate() {
        goBack(routes: &dataPath)
    }

    func resetRealEstates() {
        reset(routes: &dataPath)
    }

    func replaceRealEstates(with stack: [DataRoute]) {
        replace(stack: stack, routes: &dataPath)
    }
}
