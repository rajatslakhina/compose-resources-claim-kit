import Testing
@testable import ComposeResourcesClaimKit

/// What makes a turn about Compose resource limits, and what keeps a turn out.
struct SceneTests {
    @Test func aComposeTurnAboutLimits() {
        let scene = checker.scene(for: "Use `mem_limit`.", context: "How do I cap memory in Docker Compose?")
        #expect(scene.aboutResources && scene.ownMarker && !scene.pinned && !scene.foreign)
        let file = checker.scene(for: "```yaml\nservices:\n  api:\n    mem_limit: 512m\n```")
        #expect(file.ownMarker)
    }

    @Test func otherToolsAreLeftAlone() {
        let jetpack = "In Jetpack Compose, `remember` keeps memory limits low; the deploy limits are ignored."
        #expect(verdict(jetpack, context: "Jetpack Compose memory question").self == .noClaims)
        let podman = "With podman-compose, `deploy.resources` is ignored."
        #expect(checker.scene(for: podman).pinned)
        #expect(verdict(podman) == .noClaims)
        let k8s = "In Kubernetes, `512Mi` works for memory limits. In Compose, `512Mi` is rejected."
        #expect(checker.scene(for: k8s).foreign)
        #expect(kinds(k8s) == [.statement(.kubernetesSuffixesAccepted, says: false)])
        #expect(!checker.scene(for: "The memory limit is ignored.", context: "").aboutResources)
        #expect(checker.scene(for: "Yes, `512Mi` is 536870912 bytes.", context: "Is 512Mi binary in Kubernetes?").foreign)
        #expect(!checker.scene(for: "No.", context: "Can I copy `512Mi` from k8s into `mem_limit`?").foreign)
        #expect(checker.scene(for: "It is throttled.", context: "A Kubernetes container exceeds its limit?").foreign)
    }

    @Test func anEarlierTurnKeepsTheConversationOnLimits() {
        let earlier = checker.scene(for: "Use `mem_limit`.", context: "How do I cap memory in Docker Compose?")
        let later = SceneReader.read(answer: "Thanks.", context: "", earlier: earlier)
        #expect(later.aboutResources && !later.ownMarker)
    }
}
