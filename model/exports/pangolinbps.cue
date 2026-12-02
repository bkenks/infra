// package exports

// import (
// 	inv "github.com/bkenks/infra/model/inventory"
// )

// // host_eg: {
// //     pangolin: site: {
// //         managed: true
// //         config: {
// //             dockerSocketEnabled: true
// //         }
// //     }
// // }

// pangolinBlueprints: {
// 	sites: {
// 		if inv.hosts != _|_ if len(inv.hosts) > 0 {
// 			for n, h in inv.hosts if h.pangolin.site.managed {

//                 sites: (h.kuid): {
//                     name: n
//                     if config != _|_ {
//                         config
//                     }
//                 }
// 			}
// 		}
// 	}
// }
