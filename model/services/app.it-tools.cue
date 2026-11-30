package services

it_tools: {
    let D = self

    app_version: "latest"

    compose: {
        name: "it-tools"

        services: app: {
            image: "corentinth/it-tools:\(D.app_version)"
            ports: ["18001:80"]
        }
    }
}