package schema

#Encoding: {
	// Lowercase words joined by single underscores; letters only.
	//   ok:  "media", "media_stack", "host_net_mode"
	//   bad: "media_stack_2", "Media_Stack", "media__stack", "_media", "media_"
	#Snake: =~"^[a-z]+(_[a-z]+)*$"

	// Like #Snake, but digits are allowed anywhere except the first character.
	//   ok:  "node_1", "ipv4_addr", "s3_bucket", "host01", "v_2"
	//   bad: "1_node", "Node_1", "node__1", "_node1", "node1_"
	#SnakeWithDigits: =~"^[a-z][a-z0-9]*(_[a-z0-9]+)*$"

	// Lowercase words joined by single hyphens; letters only.
	//   ok:  "media", "media-stack", "host-net-mode"
	//   bad: "media-stack-2", "Media-Stack", "media--stack", "-media", "media-"
	#Kebab: =~"^[a-z]+(-[a-z]+)*$"

	// Like #Kebab, but digits are allowed anywhere except the first character.
	//   ok:  "node-1", "ipv4-addr", "s3-bucket", "host01", "v-2"
	//   bad: "1-node", "Node-1", "node--1", "-node1", "node1-"
	#KebabWithDigits: =~"^[a-z][a-z0-9]*(-[a-z0-9]+)*$"
}
