Product Plan

1. build the backend service that contain an livekit voice agent and offer REST api to send token to iOS APP, check the documents about the Livekit voice agent from this link:https://docs.livekit.io/agents/start/voice-ai/

need any info like API_KEY or others please let me know


2. use SwiftUI to build an iOS APP in MVVM architecture,support iOS 16, including features: 

- first screen contains a microphone button, user can tap on it to start talking with the AI voice tutor and shows up a new screen to let the user type in the topic user wants to talk about and confirm it with tapping on a button, then dismiss this topic screen 
- make the network request layer to call the backend service api
- integrate the livekit sdk base on the docs in this link:https://docs.livekit.io/transport/sdk-platforms/swift/
- after dismiss the topic screen shows the second screen talking history from both user and tutor will show up on the talking screen
- add some recommendation topics in side the topic screen just below the input field, when user tap on the recommended topic it will automatically show up inside the input field
- when user talking with the Ai tutor, add one button at the top navigation bar to make it can trigger a background mode which means user can lock the screen and still talk to the AI tutor after choosing this mode, default mode user can only talk with the AI tutor when the screen is not locked and the app is running
-add a button at the first screen named history, when every AI Tutor conversation ends, make as summary of the conversation and save it, when user tap on the history button at first screen, all conversation history should show up