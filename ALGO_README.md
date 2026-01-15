# SwipeFit Recommendation Algorithm Documentation

This document explains the inner workings of the SwipeFit recommendation engine, detailing how the algorithm learns from user interactions and what factors influence the product feed.

## 🧠 Core Concept: Vector Similarity & Soft Boosts

At its heart, SwipeFit uses **Vector Embeddings** to understand style and preference.

- **Product Embeddings**: Every clothing item is converted into a high-dimensional mathematical vector (a list of numbers) that represents its visual style, description, and features. Products with similar styles have vectors that are close together in this mathematical space.
- **User Profile Vector**: The user is also represented by a vector. Initially empty, this vector evolves in real-time as the user swipes.

The algorithm calculates the **Cosine Similarity** between the User Profile Vector and Product Vectors to rank how relevant a product is to the user's current taste.

### 🆕 Soft Boosts (Attribute Learning)
In addition to visual similarity, the algorithm now learns specific attribute preferences.

- **Concept**: Instead of strictly filtering out items (like "Only show Cotton"), the algorithm applies a **"Soft Boost"** to items that match your learned preferences.
- **Example**: If you like many "Linen" items, future Linen items get a score bonus (+15%). This means a Linen shirt that is visually different from your usual style might still appear because the material matches your taste.
- **Attributes Tracked**:
    - **Material**: Cotton, Silk, Wool, etc. (max boost: +15% per matching material)
    - **Occasion**: Formal, Casual, Sport, Lounge. (max boost: +15% per matching occasion)
    - **Brand**: Subtle boost for brands you consistently like. (max boost: +5% per matching brand)
    - **Archetype**: Style-based recommendations across categories (max boost: +20% per matching archetype)

*Note: Gender remains a strict filter.*

---

## ⚙️ How the Algorithm Works

The recommendation process follows a cyclical flow: **Filter → Score → Mix → Learn**.

### 1. Candidate Selection (The Bucket Strategy)
Instead of showing just the "best" matches (which can get boring), the app generates a "Bucket" of 10 items using a **60/30/10 Hybrid Mix**:

- **60% Core Relevance (Tier A)**: Items from the top 50 matches. These are "safe bets" that closely align with the user's profile.
- **30% Discovery (Tier B)**: Items ranked 50-150. These are slightly different styles to help the user branch out.
- **10% Wildcard (Tier C)**: Items from outside the top 150. These ensure diversity and prevent the feed from becoming an echo chamber.

*Note: Explicit user filters (Gender, Category, Color) are applied first as "hard filters".*

### 2. Learning from Interactions (The Brain)
Every swipe sends a signal that updates the User Profile Vector using a **Weighted Moving Average** with **Temporal Decay**.

#### Interaction Weights
The algorithm doesn't just see "Left" or "Right"; it analyzes *how* the user interacted:

| Action | Context | Weight | Meaning |
|--------|---------|--------|---------|
| **Swipe Right (Like)** | Details Expanded | **+1.5** | **Engaged Like**: User is highly interested (checked details). |
| **Swipe Right (Like)** | Slow (>3s) | **+1.2** | **Thoughtful Like**: User hesitated/considered the item. |
| **Swipe Right (Like)** | Standard | **+1.0** | **Standard Like**: General positive signal. |
| **Swipe Left (Dislike)**| Details Expanded | **-0.2** | **Soft Dislike**: User was interested but something was off (e.g., price). |
| **Swipe Left (Dislike)**| Standard | **-0.5** | **Standard Dislike**: Not interested. |
| **Swipe Left (Dislike)**| Fast (<0.8s) | **-0.8** | **Hard Dislike**: Immediate rejection (style is very wrong). |
| **Undo** | - | **-1.5** | **Correction**: Strong signal to reverse the previous learning. |

### 3. Profile Evolution
When a profile update occurs:
1.  **Temporal Decay**: The existing user profile is multiplied by `0.99`. This ensures that old preferences slowly fade over time, allowing the algorithm to adapt to changing moods or seasons.
2.  **Drift**: The profile vector moves towards (or away from) the item's vector based on the **Interaction Weight**.
    *   *Formula*: `NewVector = OldVector + (LearningRate * Weight * (ItemVector - OldVector))`
3.  **Attribute Update**: The weights for the item's Material, Occasion, and Brand are increased or decreased based on the swipe direction.

---

## 📊 Factors Influencing Recommendations

The algorithm considers a mix of "Hard" attributes (explicit data) and "Soft" attributes (implicit in embeddings).

### 1. Visual & Semantic Style (The Embeddings)
The most powerful factor. The embeddings (likely generated from product images and descriptions) capture abstract concepts:
- **Style Archetypes**: Minimalist, Streetwear, Bohemian, Formal, etc.
- **Visual Patterns**: Stripes, florals, complex textures.
- **Cut & Silhouette**: Oversized, slim fit, cropped.

### 2. Explicit Attributes (Parsed Data & Soft Boosts)
The app actively parses product data to fine-tune understanding:
- **Material**: (e.g., Cotton, Linen, Silk, Polyester). Parsed from product descriptions.
- **Occasion**: (e.g., Casual, Formal, Sport, Lounge). Inferred from keywords like "suit", "jogger", "blazer".
- **Category**: (e.g., T-Shirt, Pants, Dress). Used for filtering and ensuring variety.
- **Archetype Scores**: Style-based classifications (Streetwear, Minimalist, Goth, etc.) that enable cross-category recommendations. Generated using CLIP Zero-Shot Classification during data processing.

### 3. Archetype-Based Recommendations
The algorithm uses **Archetype Scores** to enable style-based recommendations across categories:

- **What are Archetypes?**: Style classifications (Streetwear, Minimalist, Goth, Vintage, Sport, Formal, Bohemian, Preppy) that capture aesthetic preferences independent of product category.
- **How it works**: 
  - Each product has archetype scores (Top 3, generated via CLIP Zero-Shot Classification)
  - When a user likes products with a certain archetype, that archetype preference is learned
  - Products matching the user's archetype preferences get a boost (up to +20%)
- **Example**: If you like Streetwear T-Shirts, the algorithm will also recommend Streetwear Jackets, even though they're different categories. This enables cross-category style recommendations.

### 4. User Behavior Metrics
- **Dwell Time**: How long a user looks at a card before swiping. Long dwell times on Likes boost the weight. Fast swipes on Dislikes increase the negative penalty.
- **Detail Expansion**: Opening the detail view is a strong proxy for "Intent", amplifying the weight of the subsequent swipe.

---

## 🛡️ Safety Mechanisms

To ensure a good user experience, the algorithm includes several safeguards:

- **Banishment**: Items with a very strong negative weight (e.g., fast dislike) are added to an exclusion list and won't be shown again.
- **Seen History**: The app tracks `seenItemIds` to prevent repeating the same items in a single session.
- **Cold Start Handling**: If a user has no history, the app starts with a randomized selection to gather initial data points before switching to personalized mode.
- **Exploration Noise**: A small random value is added to similarity scores to ensure the feed feels dynamic and not too deterministic.
