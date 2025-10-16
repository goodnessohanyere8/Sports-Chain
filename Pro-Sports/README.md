# Athletic Performance Tracking and Achievement System

## Overview

This smart contract provides a comprehensive system for managing athlete registrations, tracking performance metrics, maintaining competitive rankings, and awarding achievements on the Stacks blockchain. The contract implements multi-level authorization with roles for administrators, coaches, and athletes.

## Features

- **Athlete Registration**: Register athletes with profile information including name, sport, and age
- **Performance Tracking**: Record and verify athletic performance metrics
- **Authorization System**: Multi-tiered access control for admins, coaches, and athletes
- **Leaderboard Management**: Automatic ranking system organized by sport and event
- **Achievement System**: Configurable achievements with NFT-based reward capability
- **Data Validation**: Comprehensive input validation and error handling

## Contract Architecture

### Data Structures

#### Athlete Profiles
Stores complete athlete registration information:
- Name (up to 50 characters)
- Sport category (up to 20 characters)
- Age (1-150 years)
- Registration block height
- Active status flag

#### Performance Records
Tracks individual performance entries:
- Event name
- Performance value
- Unit of measurement
- Recording timestamp
- Verification status

#### Leaderboards
Maintains competitive rankings by:
- Sport category
- Event type
- Position ranking
- Performance values and timestamps

#### Achievements
Defines and tracks earned achievements:
- Achievement templates with requirements
- Athlete achievement records
- Verification and metadata

## Error Codes

- `ERR-UNAUTHORIZED-ACCESS (u100)`: Caller lacks required permissions
- `ERR-ATHLETE-NOT-FOUND (u101)`: Referenced athlete does not exist
- `ERR-ATHLETE-ALREADY-EXISTS (u102)`: Athlete already registered
- `ERR-INVALID-PERFORMANCE-VALUE (u103)`: Performance value out of range
- `ERR-INVALID-SPORT-TYPE (u104)`: Sport category validation failed
- `ERR-INVALID-TIME-VALUE (u105)`: Time value validation failed
- `ERR-INVALID-INPUT-PARAMETERS (u106)`: General input validation error

## Public Functions

### Athlete Management

#### register-athlete
```clarity
(register-athlete (athlete-addr principal) 
                  (athlete-name (string-ascii 50)) 
                  (athlete-sport (string-ascii 20)) 
                  (athlete-age uint))
```
Registers a new athlete in the system. Validates all inputs and prevents duplicate registrations.

**Returns**: `(ok true)` on success

#### deactivate-athlete
```clarity
(deactivate-athlete (athlete-addr principal))
```
Marks an athlete profile as inactive while preserving historical data. Can be called by the athlete themselves or the contract administrator.

**Returns**: `(ok true)` on success

### Performance Tracking

#### add-performance
```clarity
(add-performance (athlete-addr principal)
                 (event (string-ascii 50))
                 (value uint)
                 (unit (string-ascii 10)))
```
Records a new performance entry for an athlete. Automatically updates leaderboards and returns the athlete's ranking position.

**Authorization**: Athlete, authorized coach, or administrator

**Returns**: `(ok { record-id: uint, rank: uint })`

#### verify-performance
```clarity
(verify-performance (athlete-addr principal) (record-number uint))
```
Marks a performance record as verified. Only administrators and authorized coaches can verify performances.

**Returns**: `(ok true)` on success

### Coach Management

#### add-coach
```clarity
(add-coach (coach-addr principal))
```
Grants coaching privileges to a principal. Only the contract administrator can add coaches.

**Returns**: `(ok true)` on success

#### remove-coach
```clarity
(remove-coach (coach-addr principal))
```
Revokes coaching privileges from a principal. Only the contract administrator can remove coaches.

**Returns**: `(ok true)` on success

### Achievement System

#### setup-achievements
```clarity
(setup-achievements)
```
Initializes the default achievement templates. Only callable by the contract administrator.

**Default Achievements**:
- First Steps: Record your first performance
- Consistent Performer: Record 10 performances
- Verified Athlete: Get 5 verified performance records

**Returns**: `(ok true)` on success

#### grant-achievement
```clarity
(grant-achievement (athlete-addr principal) 
                   (achievement-number uint) 
                   (trigger-record (optional uint)))
```
Awards an achievement to an athlete. Can only be called by administrators or authorized coaches.

**Returns**: `(ok true)` on success

## Read-Only Functions

### Athlete Information

- `get-athlete-profile`: Retrieve complete athlete profile
- `is-athlete-active`: Check if athlete profile is active
- `get-athlete-record-count`: Get total performance records for athlete

### Performance Queries

- `get-performance`: Fetch specific performance record
- `get-latest-performance`: Retrieve athlete's most recent performance
- `get-first-performance`: Fetch athlete's first recorded performance
- `lookup-performance`: Direct lookup of performance record
- `performance-exists`: Check if specific record exists
- `is-performance-verified`: Check verification status of record

### Leaderboard Queries

- `get-leaderboard-entry`: Retrieve entry at specific position
- `get-leaderboard-size`: Get total entries in leaderboard

### Achievement Queries

- `has-achievement`: Check if athlete earned specific achievement
- `get-achievement-details`: Retrieve achievement details for athlete
- `get-achievement-template`: Get achievement definition
- `get-achievement-count`: Get total achievements earned by athlete

### Authorization Queries

- `is-coach-authorized`: Check if principal has coaching privileges
- `get-admin`: Retrieve contract administrator address

### System Statistics

- `get-total-system-records`: Get total performance records across all athletes

## Authorization Levels

### Administrator
- Full system access
- Can register athletes
- Can add/remove coaches
- Can verify performances
- Can grant achievements
- Can setup achievement templates

### Authorized Coaches
- Can record performances for any athlete
- Can verify performance records
- Can grant achievements

### Athletes
- Can record their own performances
- Can deactivate their own profile

## Validation Rules

### Input Constraints
- Principal addresses must be valid (not burn address)
- Strings must be non-empty and within length limits
- Age must be between 1 and 150
- Performance values must be positive and within system bounds (0 to 999,999,999)
- Sport names: 1-20 characters
- Event names: 1-50 characters
- Unit measurements: 1-10 characters

## Usage Examples

### Registering an Athlete
```clarity
(contract-call? .athletic-tracking register-athlete 
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  "John Doe"
  "Track"
  u25)
```

### Recording a Performance
```clarity
(contract-call? .athletic-tracking add-performance
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  "100m Sprint"
  u1050
  "seconds")
```

### Verifying a Performance
```clarity
(contract-call? .athletic-tracking verify-performance
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
  u1)
```

### Querying Athlete Profile
```clarity
(contract-call? .athletic-tracking get-athlete-profile
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## Security Considerations

- All public functions include comprehensive input validation
- Authorization checks prevent unauthorized access
- Data immutability preserves historical records
- Principal validation prevents invalid addresses
- Duplicate prevention maintains data integrity