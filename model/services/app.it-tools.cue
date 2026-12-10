package services

import (
    netwk "github.com/bkenks/infra/model/network"
    snip "github.com/bkenks/infra/model/services/snippets"
)

it_tools: {
    let D = self

    app_version: "latest"
    app_port_host: "18001"


    compose: {
        name: "it-tools"

        services: app: {
            image: "corentinth/it-tools:\(D.app_version)"
            ports: ["\(app_port_host):80"]
            labels: [
                "pangolin.public-resources.it-tools.name=IT Tools",
                "pangolin.public-resources.it-tools.mode=http",
                "pangolin.public-resources.it-tools.full-domain=tools.\(netwk.domains.ktbCloud)",
                "pangolin.public-resources.it-tools.policy=auth-pocket-id-us",
                "pangolin.public-resources.it-tools.targets[0].method=http",
                "pangolin.public-resources.it-tools.targets[0].hostname=\(snip.ips.loopback)",
                "pangolin.public-resources.it-tools.targets[0].port=\(app_port_host)",
                "pangolin.public-resources.it-tools.targets[0].healthcheck.enabled=true",
                "pangolin.public-resources.it-tools.targets[0].healthcheck.hostname=\(snip.ips.loopback)",
                "pangolin.public-resources.it-tools.targets[0].healthcheck.port=\(app_port_host)",
                "pangolin.public-resources.it-tools.targets[0].healthcheck.path=/",
                "pangolin.public-resources.it-tools.targets[0].healthcheck.scheme=http",
            ]
        }
    }
}